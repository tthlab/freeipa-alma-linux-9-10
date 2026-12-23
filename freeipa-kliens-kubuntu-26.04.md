# FreeIPA kliens csatlakoztatása Kubuntu 26.04 LTS gépen

Ez az útmutató lépésenként bemutatja, hogyan csatlakoztasd a Kubuntu 26.04 LTS munkaállomást a FreeIPA szerverhez, hogy a munkatársak a céges felhasználónevükkel és jelszavukkal jelentkezhessenek be. Előzetes Linux-tudás nélkül is követhető, de érdemes minden parancsot megérteni, mielőtt lefuttatod.

> **Előfeltétel:** A FreeIPA szervernek már működnie kell. Ez az útmutató a `freeipa-telepitesi-utmutato.md` szerinti szerverre épül (példa: `ipa01.ceg.lan`, realm: `CEG.LAN`, IP: `192.168.10.10`).

---

## 0. Mit fogsz elérni?

Csatlakozás után:

- a céges felhasználónevükkel és jelszavukkal tudnak bejelentkezni a gépre (SDDM bejelentkező képernyő),
- a Kerberos-jegy (jelszó nélküli hitelesítés) automatikusan kezelhető,
- a belső webes szolgáltatások (ha Kerberos-ra vannak állítva) jelszó megadása nélkül elérhetők,
- a `sudo` jogok a FreeIPA-ban beállított szabályok szerint működnek.

---

## 1. Előkészület – mit kell tudni előre?

Írd fel ezeket, mielőtt elkezded:

| Adat | Példa | Megjegyzés |
|---|---|---|
| IPA szerver teljes neve | `ipa01.ceg.lan` | Pontosan ez, kisbetűvel |
| Realm | `CEG.LAN` | A tartomány nagybetűs változata |
| Tartomány | `ceg.lan` | |
| IPA szerver IP-címe | `192.168.10.10` | |
| Kliens gép neve | `kubuntu-kovacs` | Egyedi legyen a hálózaton |
| Admin fiók | `admin` | Vagy egy másik rendszergazdai fiók, akinek van joga gépet felvenni |
| Admin jelszó | – | Ne írd be a parancsba, a telepítő kéri |

> **Fontos:** A gépet a FreeIPA-ban **előre fel lehet venni** (ilyenkor nem kell rendszergazdai jelszó a kliensen), de az alábbi útmutató a leggyakoribb módot mutatja: a telepítő maga veszi fel a gépet az admin jelszóval.

---

## 2. Alapok ellenőrzése a kliensen

Nyiss egy terminált (`Ctrl+Alt+T` vagy a Konsole alkalmazás), és ellenőrizz:

```bash
lsb_release -a            # Ubuntu 26.04 / Kubuntu 26.04 LTS legyen
hostnamectl               # a gép neve legyen beállítva
ip -br address            # a hálózati interfész kapjon IP-címet
ip route                  # legyen alapértelmezett átjáró
```

Ha a gép neve még nem a kívánt, állítsd be:

```bash
sudo hostnamectl set-hostname kubuntu-kovacs.ceg.lan
```

> A hosztnév **kötőjellel** és **kisbetűkkel** legyen. A `.ceg.lan` végződés a tartomány része, és a FreeIPA-hoz ezt is érdemes beírni.

Ellenőrzés:

```bash
hostname -f               # kubuntu-kovacs.ceg.lan
```

---

## 3. Hálózat: a DNS a FreeIPA szerverre mutasson

Ez a legfontosabb lépés. A kliensnek **a FreeIPA szerver DNS-ét kell használnia**, különben nem találja meg a Kerberos és LDAP szervereket.

Kubuntu alapértelmezetten a **NetworkManager**-t használja. Nézd meg a kapcsolat nevét:

```bash
nmcli connection show
```

Állítsd be a DNS-t és a keresési domaint (az `Csatlakozás neve` helyére a sajátodat írd, pl. `Wired connection 1` vagy a Wi-Fi neve):

```bash
sudo nmcli connection modify "Csatlakozás neve" \
  ipv4.dns 192.168.10.10 \
  ipv4.dns-search ceg.lan

sudo nmcli connection up "Csatlakozás neve"
```

> Ha DHCP-ről kapod a címet, és az útválasztó DNS-t oszt ki, ezt a beállítást a `ipv4.ignore-auto-dns yes` kapcsolóval lehet felülbírálni:
> ```bash
> sudo nmcli connection modify "Csatlakozás neve" ipv4.ignore-auto-dns yes
> ```

### 3.1 DNS ellenőrzése

Ubuntu alatt a névfeloldást a `systemd-resolved` végzi. Ellenőrizd:

```bash
resolvectl status
```

A kapcsolatodnál a DNS-szerver `192.168.10.10` legyen.

Teszt:

```bash
getent hosts ipa01.ceg.lan      # 192.168.10.10 jelenjen meg
dig ipa01.ceg.lan +short        # ugyanaz
dig SRV _kerberos._tcp.ceg.lan +short   # visszaadja az ipa01 nevet
```

Ha a `dig SRV` nem ad vissza semmit, a DNS nincs jól beállítva – ne folytasd a telepítést, először ezt javítsd.

---

## 4. Idő szinkronizálása

A Kerberos hitelesítés legfeljebb **5 perc** időeltérést tűr. Kubuntu alapértelmezetten a `systemd-timesyncd`-t használja, ez a FreeIPA-val is működik.

Ellenőrzés:

```bash
timedatectl
```

A `System clock synchronized: yes` sornak `yes`-nek kell lennie. Ha `no`, indítsd újra az időszinkront:

```bash
sudo systemctl restart systemd-timesyncd
```

> A telepítésnél `--no-ntp` kapcsolót fogunk használni, mert az időszinkront már kezeli a rendszer.

---

## 5. Csomagok frissítése és telepítése

```bash
sudo apt update
sudo apt full-upgrade -y
sudo reboot
```

Újraindítás után telepítsd a FreeIPA kliens csomagot:

```bash
sudo apt install -y freeipa-client
```

Ez magával hozza a szükséges függőségeket (például `sssd`, `krb5-user`, `libpam-sss`, `libnss-sss`).

Ellenőrzés:

```bash
dpkg -l | grep -E "freeipa-client|sssd"
```

---

## 6. A kliens csatlakoztatása a FreeIPA-hoz

### 6.1 A telepítő futtatása

```bash
sudo ipa-client-install \
  --domain=ceg.lan \
  --realm=CEG.LAN \
  --server=ipa01.ceg.lan \
  --hostname=kubuntu-kovacs.ceg.lan \
  --mkhomedir \
  --no-ntp \
  -p admin
```

Magyarázat:

| Kapcsoló | Jelentés |
|---|---|
| `--domain` | A tartomány neve |
| `--realm` | A Kerberos realm (nagybetűs) |
| `--server` | A FreeIPA szerver teljes neve |
| `--hostname` | A kliens gép teljes neve |
| `--mkhomedir` | Első bejelentkezéskor automatikusan létrehozza a home könyvtárat |
| `--no-ntp` | Nem nyúl az időszinkronhoz, mert azt már kezeli a `systemd-timesyncd` |
| `-p admin` | Az a fiók, amellyel a gépet felvesszük a FreeIPA-ba |

A telepítő kéri az **admin jelszót**. Ne írd a parancsba, hogy ne kerüljön a shell előzményekbe.

Több kérdést is feltehet (például a DNS-frissítésre vagy a `sudo` beállításra). Ha nem vagy biztos benne, hagyd az alapértelmezett választ (`Y` vagy Enter).

A sikeres csatlakozás végén ezt látod:

```
Client configuration complete.
```

> **Ha a gép már szerepel a FreeIPA-ban** (például korábban már csatlakozott), a `--force-join` kapcsolóval lehet újracsatlakoztatni:
> ```bash
> sudo ipa-client-install --force-join ... -p admin
> ```

### 6.2 Biztonsági mentések a kliens konfigurációjáról

A telepítő a régi konfigurációs fájlokat `.ipa.bak` kiterjesztéssel elmenti (pl. `/etc/krb5.conf.ipa.bak`). Ezeket ne töröld azonnal, ha valami nem működik, innen vissza lehet állítani.

---

## 7. Ellenőrzés a kliensen

### 7.1 Felhasználó ellenőrzése

Válassz egy létező FreeIPA felhasználót (például `kovacs.janos`):

```bash
id kovacs.janos
getent passwd kovacs.janos
```

Ha a felhasználó adatai megjelennek, az NSS/SSSD jól működik.

### 7.2 Kerberos jegy kérése

```bash
kinit kovacs.janos
```

Add meg a jelszót. Ha a fiók első bejelentkezésnél jelszócserét kér, azt itt kell megtenni.

```bash
klist
```

A jegy lejárati ideje és a `krbtgt/CEG.LAN@CEG.LAN` bejegyzés megjelenik.

Kijelentkezés a jegyből:

```bash
kdestroy
```

### 7.3 Állapot a `sssd` szolgáltatással

```bash
sudo systemctl status sssd
sudo sssctl domain-status ceg.lan --online
```

Az `Online status: Online` sornak kell megjelennie.

---

## 8. Bejelentkezés a grafikus felületen (SDDM)

Kubuntu 26.04 alapértelmezetten az **SDDM** bejelentkező képernyőt használja. A FreeIPA-s felhasználók általában **nem jelennek meg a listában**, ezért a felhasználónevet kézzel kell beírni.

1. A bejelentkezési képernyőn kattints a **felhasználónév mezőre**, és írd be: `kovacs.janos`
2. Add meg a jelszót.
3. Az első bejelentkezéskor a rendszer kérheti a jelszó megváltoztatását.

> Ha a bejelentkezés nem működik, ellenőrizd a 7.1 és 7.2 lépéseket. Ha ezek rendben vannak, nézd meg az SDDM naplóját:
> ```bash
> journalctl -u sddm -b
> ```

### 8.1 Felhasználólista elrejtése (opcionális)

Ha a munkatársak nevei látszódnak a bejelentkezési képernyőn, ezt kikapcsolhatod. Hozz létre egy konfigurációs fájlt:

```bash
sudo nano /etc/sddm.conf.d/10-ipa.conf
```

Tartalma:

```ini
[Users]
HideUsers=*
HideShells=*
```

Mentés után indítsd újra az SDDM-et (vagy a gépet).

---

## 9. Home könyvtár létrehozása ellenőrzése

A `--mkhomedir` kapcsoló általában automatikusan gondoskodik a home könyvtárról, de Ubuntu alatt érdemes ellenőrizni:

```bash
pam-auth-update
```

A `pam-auth-update` megnyitja a PAM profilokat. Ha a **„Create home directory on login”** nincs bepipálva, pipáld be, majd `OK`.

Teszt: jelentkezz be egy FreeIPA felhasználóval a terminálban:

```bash
su - kovacs.janos
```

Ha a home könyvtár nem jött létre, ellenőrizd a `pam-auth-update` beállítást, és nézd meg a `journalctl -u sssd -b` naplót.

---

## 10. Sudo jogok beállítása

A FreeIPA-ban a sudo jogokat **központilag** kell kezelni. Alapértelmezetten a FreeIPA-s felhasználók nem kapnak sudo jogot a kliensen.

### 10.1 Csoport és szabály a szerveren

A szerveren (admin fiókkal, `kinit admin` után):

```bash
ipa group-add rendszergazdak --desc="Helyi rendszergazdák"
ipa group-add-member rendszergazdak --users=kovacs.janos
```

Sudo szabály létrehozása, amely az összes kliensen engedélyezi a csoportnak:

```bash
ipa sudorule-add rendszergazdak-sudo --desc="Teljes sudo jog"
ipa sudorule-add-user rendszergazdak-sudo --groups=rendszergazdak
ipa sudorule-mod rendszergazdak-sudo --hostcat=all --cmdcat=all
```

> A `--hostcat=all --cmdcat=all` minden gépen és minden paranccsal engedi a sudo-t. Kkv-ban ez gyakori, de ha szűkíteni akarod, a `--hosts=` és `--commands=` kapcsolókat használd.

### 10.2 Ellenőrzés a kliensen

Jelentkezz be a FreeIPA felhasználóval, majd:

```bash
sudo -l
```

Ha a `(ALL : ALL) ALL` sor látszik, a sudo jog működik.

> **Figyelem:** A Kubuntu helyi `sudo` csoportja nem érintett. Ha a FreeIPA-s felhasználónak sudo jogot akarsz adni, mindig a FreeIPA sudo szabályán keresztül tedd.

---

## 11. Hibaelhárítás

| Tünet | Lehetséges ok | Megoldás |
|---|---|---|
| `ipa-client-install` hibával áll le | DNS nem oldja fel az IPA szervert | `getent hosts ipa01.ceg.lan`, `resolvectl status` |
| `Cannot contact any KDC` | Tűzfal vagy DNS hiba | `dig SRV _kerberos._tcp.ceg.lan`, `nc -vz ipa01.ceg.lan 88` |
| `Clock skew too great` | Időeltérés | `timedatectl`, `sudo systemctl restart systemd-timesyncd` |
| Felhasználó nem látszik a `getent`-ben | SSSD nem fut vagy offline | `sudo systemctl restart sssd`, `sudo sssctl domain-status ceg.lan --online` |
| SDDM nem fogadja a jelszót | PAM vagy SSSD hiba | `journalctl -u sddm -b`, `journalctl -u sssd -b` |
| Nincs home könyvtár | `mkhomedir` nincs engedélyezve | `pam-auth-update` (lásd 9. fejezet) |
| Sudo nem működik | Sudo szabály hiányzik | `sudo -l`, szerveren `ipa sudorule-show` |

Naplók:

```bash
sudo journalctl -u sssd -b
sudo tail -n 100 /var/log/sssd/sssd.log
sudo tail -n 100 /var/log/ipaclient-install.log
```

---

## 12. Kliens eltávolítása a FreeIPA-ból

Ha a gépet le kell választani (pl. kiadás vagy átállás miatt):

```bash
sudo ipa-client-install --uninstall
```

Ezután a szerveren is érdemes törölni a gépet:

```bash
ipa host-del kubuntu-kovacs.ceg.lan
```

---

## 13. Gyakori parancsok összefoglalása

| Feladat | Parancs |
|---|---|
| Csatlakozás a FreeIPA-hoz | `sudo ipa-client-install --domain=ceg.lan --realm=CEG.LAN --server=ipa01.ceg.lan --mkhomedir --no-ntp -p admin` |
| Felhasználó ellenőrzése | `getent passwd kovacs.janos` |
| Jegy kérése | `kinit kovacs.janos` |
| Jegyek listázása | `klist` |
| Jegy törlése | `kdestroy` |
| SSSD állapot | `sudo sssctl domain-status ceg.lan --online` |
| Sudo jogok | `sudo -l` |
| Eltávolítás | `sudo ipa-client-install --uninstall` |

---

## 14. Ellenőrző lista

- [ ] Kubuntu 26.04 LTS telepítve és frissítve (`sudo apt full-upgrade`)
- [ ] Hosztnév beállítva (`hostname -f` → `kubuntu-kovacs.ceg.lan`)
- [ ] DNS a FreeIPA szerverre mutat (`resolvectl status`)
- [ ] `dig SRV _kerberos._tcp.ceg.lan` visszaad eredményt
- [ ] Időszinkron rendben (`timedatectl` → `synchronized: yes`)
- [ ] `freeipa-client` telepítve
- [ ] `ipa-client-install` sikeresen lefutott (`Client configuration complete.`)
- [ ] `getent passwd kovacs.janos` visszaadja a felhasználót
- [ ] `kinit kovacs.janos` és `klist` működik
- [ ] `sssctl domain-status` → `Online`
- [ ] Bejelentkezés SDDM-en FreeIPA felhasználóval működik
- [ ] Home könyvtár létrejön első bejelentkezéskor
- [ ] Sudo szabály tesztelve (`sudo -l`)

---

*Verzió: 1.0 · Célrendszer: Kubuntu 26.04 LTS · FreeIPA kliens (`freeipa-client`)*
