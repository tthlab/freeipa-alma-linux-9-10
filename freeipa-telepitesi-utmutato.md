# FreeIPA telepítési útmutató AlmaLinuxon

Ez az útmutató lépésenként végigvezet egy FreeIPA szerver telepítésén AlmaLinux 9 alatt. Előzetes Linux-tudás nélkül is követhető, de érdemes minden parancsot megérteni, mielőtt lefuttatod.

---

## 0. Mi a FreeIPA és miért használjuk?

A **FreeIPA** egy központi azonosítási rendszer, amely egy helyen kezeli:

- **felhasználókat és csoportokat** (egy jelszóval be lehet lépni a gépekre és a szolgáltatásokra),
- **Kerberos** hitelesítést (jelszó nélküli, egyszeri bejelentkezés),
- **LDAP** könyvtárat (a felhasználók adatai),
- **DNS**-t (opcionálisan, a belső névfeloldáshoz),
- **belső tanúsítványkezelést** (CA, saját HTTPS-tanúsítványok),
- **sudo-szabályokat** és **SSH-kulcsokat** központilag.

Kkv-környezetben ez azt jelenti, hogy a munkatárs egyszer kap felhasználónevet és jelszót, és ezzel lép be a Linux gépekre, a belső webes felületekre és a fájlmegosztásra is.

---

## 1. Előkészület – mit kell előre eldönteni?

Mielőtt bármit telepítesz, döntsd el ezeket, és írd le őket. A későbbi átállítás nagyon nehéz, ezért érdemes gondosan választani.

| Beállítás | Példa | Megjegyzés |
|---|---|---|
| Szerver hosztneve (FQDN) | `ipa01.ceg.lan` | Csak kisbetű, pont a tartománynév előtt. **Ne használj `.local` végződést**, mert az mDNS-sel ütközik. |
| Tartomány (domain) | `ceg.lan` | DNS-névtér. Belső használatra `.lan`, `.intern` vagy saját, megvásárolt domain alatti al-domain ajánlott. |
| Kerberos realm | `CEG.LAN` | A tartomány nagybetűs változata. Általában így kell lennie. |
| Szerver IP-címe | `192.168.10.10` | **Fix**, nem DHCP-ről kapott cím. |
| Hálózat | `192.168.10.0/24` | A fordított DNS-zónához kell. |
| Upstream DNS | `192.168.10.1` vagy `1.1.1.1` | A külső nevek feloldásához. |
| Admin jelszó | – | Min. 8 karakter, de kkv-ban legyen erősebb (12+ karakter). Jegyezd fel biztonságosan. |
| Directory Manager jelszó | – | Az LDAP "rendszergazdája". Ritkán kell, de **ugyanolyan fontos**, mint az admin jelszó. |

> **Fontos:** A FreeIPA-t érdemes **önálló, dedikált virtuális gépen** vagy fizikai szerveren futtatni. Ne kerüljön egy gépre másik nagy szolgáltatással. Ajánlott minimum: **2 vCPU, 4 GB RAM, 20 GB diszk** (kisebb cégnél), nagyobbnál 8 GB RAM.

---

## 2. Az operációs rendszer telepítése

1. Tölts le az AlmaLinux 9 **minimal** ISO-t: <https://almalinux.org/get-almalinux/>
2. Telepítésnél:
   - **Software selection:** *Minimal Install*
   - **Network & Host Name:** állítsd be a hosztnevet (pl. `ipa01.ceg.lan`) és a statikus IP-t (lásd 3. fejezet)
   - **Installation Destination:** automatikus particionálás megfelel
   - **Root password** és egy **admin felhasználó** (`wheel` csoporttal) beállítása
3. A telepítés után indítsd újra, majd jelentkezz be az admin felhasználóval.

> **Frissítés:** Telepítés után mindig futtasd le:
> ```bash
> sudo dnf update -y
> sudo reboot
> ```

---

## 3. Hálózat beállítása

### 3.1 Ellenőrzés

```bash
hostnamectl                 # a hosztnév legyen ipa01.ceg.lan
ip -br address              # a fix IP-cím legyen látható
ip route                    # az alapértelmezett átjáró legyen látható
```

### 3.2 Statikus IP beállítása (ha még nem állítottad be)

Nézd meg a kapcsolat nevét:

```bash
nmcli connection show
```

Állítsd be a statikus címet (az `ens192` helyére a saját interfész nevedet írd):

```bash
sudo nmcli connection modify ens192 \
  ipv4.method manual \
  ipv4.addresses 192.168.10.10/24 \
  ipv4.gateway 192.168.10.1 \
  ipv4.dns 127.0.0.1 \
  ipv4.dns-search ceg.lan

sudo nmcli connection up ens192
```

> `ipv4.dns 127.0.0.1` azért kell, mert a FreeIPA DNS-e a helyi gépen fog futni. Ha nem használod az IPA-DNS-t, írd be a belső DNS-szervered címét.

### 3.3 Hosztnév és `/etc/hosts`

```bash
sudo hostnamectl set-hostname ipa01.ceg.lan
```

Szerkeszd a `/etc/hosts` fájlt:

```bash
sudo nano /etc/hosts
```

Legyen benne (az IP-t és a neveket a sajátodra cseréld):

```
127.0.0.1   localhost localhost.localdomain
192.168.10.10   ipa01.ceg.lan ipa01
```

> **Ellenőrzés:** `hostname -f` kimenete pontosan `ipa01.ceg.lan` legyen.

### 3.4 Időszinkron (NTP / chrony)

A Kerberos hitelesítés **max. 5 perces** időeltérést tűr. Ezért kötelező a pontos idő.

```bash
sudo dnf install -y chrony
sudo systemctl enable --now chronyd
chronyc tracking
```

Ha van belső NTP-szervered, add hozzá a `/etc/chrony.conf` fájlhoz a `server` sort. Ellenkező esetben az alapértelmezett pool-szerverek megfelelnek.

---

## 4. Tűzfal és SELinux

### 4.1 Tűzfal

A FreeIPA-nak több portot kell nyitva tartania. A szükséges szolgáltatások:

```bash
sudo firewall-cmd --permanent --add-service=freeipa-ldap
sudo firewall-cmd --permanent --add-service=freeipa-ldaps
sudo firewall-cmd --permanent --add-service=dns
sudo firewall-cmd --permanent --add-service=kerberos
sudo firewall-cmd --permanent --add-service=kpasswd
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-service=https
sudo firewall-cmd --permanent --add-service=ntp
sudo firewall-cmd --reload
```

Ellenőrzés:

```bash
sudo firewall-cmd --list-services
```

### 4.2 SELinux

**Ne kapcsold ki!** Az AlmaLinux alapértelmezetten `enforcing` módban fut, és a FreeIPA ezzel együtt működik.

```bash
getenforce        # elvárt: Enforcing
```

---

## 5. A FreeIPA szerver telepítése

### 5.1 Csomagok telepítése

```bash
sudo dnf install -y ipa-server ipa-server-dns bind-dyndb-ldap
```

- `ipa-server` – maga a FreeIPA szerver
- `ipa-server-dns` – az integrált DNS-szolgáltatás
- `bind-dyndb-ldap` – a DNS és az LDAP összekötése

### 5.2 Telepítő futtatása

**A parancs futtatása előtt ellenőrizd a 3. és 4. fejezetet!**

Javasolt parancs DNS-sel, automatikus fordított zónával, és upstream DNS-szerverrel:

```bash
sudo ipa-server-install \
  --domain=ceg.lan \
  --realm=CEG.LAN \
  --hostname=ipa01.ceg.lan \
  --ip-address=192.168.10.10 \
  --setup-dns \
  --forwarder=192.168.10.1 \
  --auto-reverse \
  --no-ntp \
  --mkhomedir
```

Magyarázat:

| Kapcsoló | Jelentés |
|---|---|
| `--domain` | A tartomány neve |
| `--realm` | A Kerberos realm (nagybetűs) |
| `--hostname` | A szerver teljes neve |
| `--ip-address` | A szerver IP-címe |
| `--setup-dns` | Integrált DNS-szerver telepítése |
| `--forwarder` | Upstream DNS, külső nevekhez. Több is megadható. Ha nincs, használd a `--no-forwarders` kapcsolót. |
| `--auto-reverse` | Fordított DNS-zóna automatikus létrehozása |
| `--no-ntp` | Nem állítja át a chrony-t, mert azt már beállítottuk |
| `--mkhomedir` | Bejelentkezéskor automatikusan létrehozza a home könyvtárat |

**A telepítő kérni fogja:**
1. **Directory Manager jelszót** (min. 8 karakter)
2. **IPA admin jelszót** (min. 8 karakter)

> **Ne írd a jelszót a parancsba** (pl. `--admin-password=...`), mert az bekerül a shell előzményekbe. Hagyd, hogy a telepítő interaktívan kérje.

A telepítés **10–20 percig** tarthat. Ha hibát ír ki, **ne próbáld újra azonnal**. Először nézd meg a naplót (lásd 9. fejezet).

### 5.3 Sikeres telepítés jelei

A végén ilyesmit kell látnod:

```
Setup complete
```

és a kiírt összefoglalóban az admin felhasználó és a szerver adatai.

---

## 6. Első bejelentkezés és ellenőrzés

### 6.1 Kerberos jegy kérése

```bash
kinit admin
```

Add meg az admin jelszót. Ellenőrzés:

```bash
klist
```

### 6.2 Állapot ellenőrzése

```bash
sudo ipactl status
```

Minden szolgáltatásnak `RUNNING` állapotúnak kell lennie.

### 6.3 Webes felület

Nyisd meg böngészőben: **https://ipa01.ceg.lan**

- Felhasználónév: `admin`
- Jelszó: az admin jelszó

> A böngésző figyelmeztetést adhat a tanúsítványról, mert a FreeIPA saját CA-ja állítja ki. Ezt a CA-t a kliens gépekre telepítve (lásd 8. fejezet) a figyelmeztetés eltűnik.

### 6.4 Első felhasználó létrehozása

Ne az admin fiókkal dolgozz mindennap. Hozz létre külön fiókot minden munkatársnak:

```bash
ipa user-add kovacs.janos \
  --first=János \
  --last=Kovács \
  --email=kovacs.janos@ceg.lan \
  --password
```

Teszt:

```bash
ipa user-show kovacs.janos
```

---

## 7. DNS ellenőrzése

```bash
dig @127.0.0.1 ipa01.ceg.lan +short        # 192.168.10.10 legyen
dig @127.0.0.1 google.com +short           # külső név is feloldódjon
dig @127.0.0.1 -x 192.168.10.10 +short     # fordított név: ipa01.ceg.lan.
```

Ha bármelyik nem működik, nézd meg a forwarder beállítást és a tűzfalat.

---

## 8. Kliens gépek csatlakoztatása

Minden Linux gépet, amit a FreeIPA-hoz szeretnél csatlakoztatni, az alábbi lépésekkel tudsz hozzáadni.

### 8.1 Előfeltételek a kliensen

- Fix IP-cím vagy DHCP-ből kapott, de a DNS-ben rögzített cím
- A kliens **használja** az IPA szervert DNS-ként (`/etc/resolv.conf` vagy NetworkManager beállítás)
- Pontos idő (chrony)

DNS beállítása a kliensen:

```bash
sudo nmcli connection modify <kapcsolat-neve> ipv4.dns 192.168.10.10 ipv4.dns-search ceg.lan
sudo nmcli connection up <kapcsolat-neve>
```

### 8.2 Kliens csomag és csatlakozás

```bash
sudo dnf install -y ipa-client
```

```bash
sudo ipa-client-install \
  --domain=ceg.lan \
  --realm=CEG.LAN \
  --server=ipa01.ceg.lan \
  --mkhomedir \
  --no-ntp \
  -p admin
```

A telepítő kéri az admin jelszót. Sikeres csatlakozás után a végén ilyet látsz: `Client configuration complete.`

### 8.3 Ellenőrzés a kliensen

```bash
id kovacs.janos                  # felhasználó adatai látszanak
getent passwd kovacs.janos       # LDAP-ból érkezik
kinit kovacs.janos               # jelszóval bejelentkezés
```

Bejelentkezés gépre (SSH vagy konzol) a FreeIPA-s felhasználóval már működik.

### 8.4 Gép eltávolítása a FreeIPA-ból

```bash
sudo ipa-client-install --uninstall
```

---

## 9. Hibaelhárítás

| Tünet | Lehetséges ok | Megoldás |
|---|---|---|
| `ipa-server-install` hibával leáll | Hiányzó DNS, rossz hosztnév, foglalt port | `hostname -f` ellenőrzése, `ss -tulpn` a portokra, napló megnézése |
| Naplófájl | Telepítési részletek | `/var/log/ipaserver-install.log` |
| `kinit` "Cannot contact any KDC" | Tűzfal vagy DNS | `firewall-cmd --list-services`, `dig ipa01.ceg.lan` |
| `Clock skew too great` | Időeltérés | `chronyc tracking`, időszinkron javítása |
| Kliens nem talál szervert | DNS nem az IPA-ra mutat | `/etc/resolv.conf` vagy nmcli DNS beállítás |
| Szolgáltatás nem fut | Egyéb hiba | `sudo ipactl status`, `journalctl -u ipa --since today` |

Hasznos parancsok:

```bash
sudo ipactl restart
sudo systemctl status named-pkcs11
journalctl -xe
```

---

## 10. Mentés és visszaállítás

A FreeIPA-t **rendszeresen mentsd**, mert ez a cég azonosítási központja.

### 10.1 Teljes mentés

```bash
sudo ipa-backup
```

A mentés helye: `/var/lib/ipa/backup/`. Ezt **másik gépre vagy külső tárolóra is másold** (pl. `rsync` vagy `rclone`).

### 10.2 Mentés ütemezése

Ütemezett, napi mentés `cron`-nal:

```bash
sudo crontab -e
```

Sor hozzáadása (minden nap 02:00-kor):

```
0 2 * * * /usr/sbin/ipa-backup --data --online >/dev/null 2>&1
```

### 10.3 Visszaállítás

```bash
sudo ipa-restore /var/lib/ipa/backup/<mentés-mappa>
```

> A visszaállítás előtt **mindig tesztelj egy másolaton** (VM snapshot), és ne élesben próbáld először.

### 10.4 Virtuális gép snapshot

Ha VM-ben fut a FreeIPA, a **telepítés után** és **nagyobb változtatások előtt** készíts snapshotot. Ez a leggyorsabb visszaút.

---

## 11. Biztonsági ajánlások kkv-nak

- **Admin fiók:** használd csak rendszergazdai feladatokra. Napi munkához saját fiók.
- **Jelszó-szabályzat:** állítsd be a `ipa pwpolicy-mod` paranccsal (pl. min. 12 karakter, lejárat 180 nap).
- **Kétfaktoros azonosítás (OTP):** FreeIPA támogatja, az admin felületen érhető el.
- **Mentések:** napi mentés, külön helyen tárolva, és havonta visszaállítási teszt.
- **Frissítés:** `sudo dnf update -y` heti rendszerességgel, ütemezett ablakban.
- **Hozzáférés:** a FreeIPA-t ne tedd ki nyilvános internetre. VPN vagy belső hálózat mögött üzemeltesd.
- **Naplózás:** a `/var/log/` és a `journalctl` rendszeres ellenőrzése.

---

## 12. Gyakori parancsok összefoglalása

| Feladat | Parancs |
|---|---|
| Bejelentkezés Kerberos-szal | `kinit admin` |
| Jegyek listázása | `klist` |
| Felhasználó létrehozása | `ipa user-add <név> --first=... --last=... --password` |
| Felhasználó zárolása | `ipa user-disable <név>` |
| Felhasználó feloldása | `ipa user-enable <név>` |
| Jelszó visszaállítása | `ipa passwd <név>` |
| Csoport létrehozása | `ipa group-add <csoport>` |
| Felhasználó csoportba | `ipa group-add-member <csoport> --users=<név>` |
| Szolgáltatások állapota | `sudo ipactl status` |
| Mentés | `sudo ipa-backup` |

---

## 13. Ellenőrző lista

Telepítés után pipáld ki:

- [ ] Hosztnév: `hostname -f` → `ipa01.ceg.lan`
- [ ] Statikus IP-cím beállítva
- [ ] Chrony működik, `chronyc tracking` rendben
- [ ] Tűzfal szolgáltatások beállítva
- [ ] SELinux `Enforcing`
- [ ] `ipa-server-install` sikeresen lefutott
- [ ] `kinit admin` sikeres
- [ ] `sudo ipactl status` – minden `RUNNING`
- [ ] Webes felület elérhető: https://ipa01.ceg.lan
- [ ] DNS feloldás működik (belső és külső név)
- [ ] Legalább egy kliens csatlakoztatva és tesztelve
- [ ] Első mentés elkészült és másolva van
- [ ] Snapshot vagy mentés a telepítés után

---

## Függelék: Eltávolítás (csak teszteléshez!)

Ha a telepítést újra kell kezdeni, előbb **a szerver eltávolítása** szükséges:

```bash
sudo ipa-server-install --uninstall
```

Ezután a rendszer tisztítása után újra futtatható a 5.2 fejezet szerinti parancs. **Élesben ezt soha ne csináld mentés nélkül.**

---

*Verzió: 1.0 · Célrendszer: AlmaLinux 9 · FreeIPA 4.x*
