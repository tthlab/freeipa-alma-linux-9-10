# FreeIPA Szerver Telepítési és Alapbeállítási Útmutató (KKV Környezet)

**Célcsoport:** Rendszergazdák, junior IT kollégák, üzemeltetők (előzetes FreeIPA tudás nem szükséges).  
**Operációs rendszer:** AlmaLinux 9 (ajánlott stabil vállalati kiadás, 10 éves támogatási ciklussal).  
**Verzió:** 1.0  

---

## 1. Mi az a FreeIPA és miért jó a KKV-nak?

A **FreeIPA** (Identity, Policy, Audit) a Linux világ „Active Directory”-ja. Egyetlen központi helyről kezelheted vele:
* A felhasználók fiókjait és jelszavait (Kerberos / LDAP).
* A gépek (Linux szerverek, munkaállomások) beléptetését és jogosultságait.
* A `sudo` jogokat (ki milyen parancsot futtathat rootként).
* A belső **DNS** szervert és a **SSL tanúsítványokat** (belső CA).

---

## 2. Előfeltételek és tervezés (Mielőtt elkezded!)

A FreeIPA **nagyon érzékeny** a hálózati névfeloldásra (DNS) és a pontos rendszeridőre. Ha ezek rosszak, a telepítés biztosan elbukik.

### Hardverigény (Minimum / Ajánlott KKV-hoz)
* **CPU:** 2 vCPU (4 ajánlott)
* **RAM:** 2 GB (4 GB ajánlott – a Java és a Directory Server miatt)
* **Tárhely:** 20 GB (40 GB ajánlott)

### Tervezési paraméterek (Írd be a saját adataidat!)
Ebben az útmutatóban a következő példaadatokat használjuk. A telepítés során cseréld le ezeket a saját céged adataira:

| Paraméter | Példa érték | Leírás |
| :--- | :--- | :--- |
| **IP-cím** | `192.168.10.10` | Statikus (fix) IPv4 cím |
| **Alhálózati maszk** | `/24` (`255.255.255.0`) | Hálózati maszk |
| **Átjáró (Gateway)** | `192.168.10.1` | Router IP-címe |
| **Domain név** | `ceg.local` | Belső domain (vagy pl. `int.ceg.hu`) |
| **Szerver teljes neve (FQDN)** | `ipa01.ceg.local` | Hostnév + domain név |
| **Kerberos Realm** | `CEG.LOCAL` | Mindig **nagybetűs** domain név |
| **DNS Forwarder** | `1.1.1.1` / `8.8.8.8` | Külső DNS (pl. Cloudflare/Google vagy a router) |

> **Tipp:** KKV környezetben kerüljük a `.local` végződést, ha sok Apple (Mac) gép van a hálózaton (mDNS ütközés miatt). Ideális a `corp.sajatdomain.hu` vagy `ad.sajatdomain.hu`. Ebben a dokumentumban az érthetőség kedvéért a `ceg.lan` / `ipa01.ceg.lan` példát használjuk.

---

## 3. Rendszer-előkészítés (AlmaLinux 9)

Lépj be a szerverre `root`-ként (vagy használj `sudo`-t minden parancs előtt).

### 3.1. Rendszer frissítése
Győződj meg róla, hogy minden csomag naprakész.

```bash
dnf update -y
reboot
```

### 3.2. Statikus IP-cím beállítása
A FreeIPA szervernek **mindig fix IP-címe** kell, hogy legyen. Nézzük meg a hálózati kártya nevét:

```bash
nmcli device status
```
Tegyük fel, hogy a kártya neve `ens192` (vagy `eth0` / `enp0s3`). Nézzük meg a kapcsolat nevét is:
```bash
nmcli connection show
```

Állítsuk be a statikus IP-t, az átjárót és a DNS-t (a parancsban az `ens192`-t cseréld le a sajátodra!):

```bash
nmcli con mod ens192 ipv4.addresses 192.168.10.10/24
nmcli con mod ens192 ipv4.gateway 192.168.10.1
nmcli con mod ens192 ipv4.dns "127.0.0.1 1.1.1.1"
nmcli con mod ens192 ipv4.dns-search "ceg.lan"
nmcli con mod ens192 ipv4.method manual
nmcli con up ens192
```
*Megjegyzés: Az elsődleges DNS a `127.0.0.1` lesz, mivel a FreeIPA saját DNS-t fog futtatni.*

### 3.3. Hostnév és `/etc/hosts` beállítása
Állítsuk be a szerver teljes nevét (FQDN):

```bash
hostnamectl set-hostname ipa01.ceg.lan
```

Ellenőrizzük az `/etc/hosts` fájlt. A FreeIPA telepítő megköveteli, hogy a szerver saját neve a **valódi IP-címére** mutasson, ne a `127.0.0.1`-re!

```bash
echo "192.168.10.10 ipa01.ceg.lan ipa01" >> /etc/hosts
```

Ellenőrizzük, hogy jól működik-e:
```bash
hostname -f
# Várt kimenet: ipa01.ceg.lan

ping -c 2 ipa01.ceg.lan
# Várt kimenet: 192.168.10.10 válaszol
```

### 3.4. Időszinkronizáció (Chrony) és időzóna
A Kerberos hitelesítés elromlik, ha a szerver és a kliensek órája között **több mint 5 perc** eltérés van.

```bash
timedatectl set-timezone Europe/Budapest
systemctl enable --now chronyd
chronyc sources
```

### 3.5. Tűzfal (firewalld) beállítása
Nyissuk meg a FreeIPA működéséhez szükséges portokat a tűzfalon:

```bash
firewall-cmd --permanent --add-service={freeipa-ldap,freeipa-ldaps,dns,ntp}
firewall-cmd --permanent --add-port={80/tcp,443/tcp,389/tcp,636/tcp,88/tcp,464/tcp,53/tcp,88/udp,464/udp,53/udp,123/udp}
firewall-cmd --reload
```

Ellenőrzés:
```bash
firewall-cmd --list-all
```

### 3.6. SELinux ellenőrzése
A FreeIPA-t kifejezetten úgy tervezték, hogy **bekapcsolt SELinux (Enforcing)** mellett fusson. **NE kapcsold ki!**

```bash
getenforce
# Várt kimenet: Enforcing
```

---

## 4. A FreeIPA telepítése

AlmaLinux 9 alatt a csomagok közvetlenül az AppStream tárolóból érhetők el.

### 4.1. Csomagok telepítése
Telepítsük a FreeIPA szervert és a beépített DNS szerver modult:

```bash
dnf install -y ipa-server ipa-server-dns
```

### 4.2. Telepítővarázsló indítása
A telepítést a következő paranccsal indítjuk el (ez fog végigvezetni a beállításokon):

```bash
ipa-server-install --setup-dns --auto-forwarders
```
*(Megjegyzés: Az `--auto-forwarders` a `/etc/resolv.conf`-ban lévő külső DNS-eket használja továbbítónak, ha nem talál belső rekordot.)*

### 4.3. A varázsló kérdéseinek megválaszolása (Lépésről lépésre)

1. **`Server host name [ipa01.ceg.lan]:`**  
   Nyomj `Enter`-t (elfogadja az alapértelmezettet).
2. **`Please confirm the domain name [ceg.lan]:`**  
   Nyomj `Enter`-t.
3. **`Please provide a realm name [CEG.LAN]:`**  
   Nyomj `Enter`-t.
4. **`Directory Manager password:`**  
   Adj meg egy **nagyon erős jelszót** (minimum 8 karakter). Ez a belső LDAP adatbázis "root" jelszava. **Mentsd el jelszókezelőbe (pl. Bitwarden / KeePass)!**
5. **`IPA admin password:`**  
   Ez lesz a webes felületre és parancssorba belépő `admin` felhasználó jelszava. Szintén legyen erős, és mentsd el!
6. **`Do you want to configure the reverse zone? [yes]:`**  
   Írd be: `yes` (vagy nyomj `Enter`-t).
7. **`Please specify the reverse zone name [10.168.192.in-addr.arpa.]:`**  
   Nyomj `Enter`-t.
8. **`Continue to configure the system with these values? [no]:`**  
   Ellenőrizd az összefoglalót. Ha minden stimmel, írd be: `yes`.

A telepítés elindul. Hardvertől függően **5-10 percig** is eltarthat. A végén ezt az üzenetet kell látnod:
> `Setup complete`

---

## 5. Telepítés utáni ellenőrzés

### 5.1. Kerberos jegy lekérése (Bejelentkezés parancssorban)
Teszteljük, hogy az `admin` felhasználóval kapunk-e Kerberos jegyet:

```bash
kinit admin
```
Add meg az `IPA admin password`-ot. Ezután ellenőrizd a jegyet:
```bash
klist
```

### 5.2. Szolgáltatások állapotának ellenőrzése
```bash
ipactl status
```
Minden szolgáltatás mellett `RUNNING` feliratnak kell szerepelnie.

### 5.3. Webes felület (Web UI) elérése
Nyiss meg egy böngészőt a saját gépeden, és írd be:
`https://ipa01.ceg.lan` (Ha a saját géped még nem a FreeIPA DNS-ét használja, vedd fel a saját géped `hosts` fájljába a `192.168.10.10 ipa01.ceg.lan` sort).

* **Felhasználónév:** `admin`
* **Jelszó:** A telepítéskor megadott IPA admin jelszó.
* *Megjegyzés:* A böngésző először figyelmeztetni fog az önaláírt (belső CA) tanúsítványra. Ez normális, fogadd el a kivételt.

---

## 6. Első KKV üzemeltetői teendők

1. **Hálózati DHCP módosítása:** A routeren / DHCP szerveren állítsd be, hogy a kliens gépek elsődleges DNS-ként a **`192.168.10.10`**-et kapják meg.
2. **Belső DNS rekordok felvétele:** A Web UI-n (*Network Services -> DNS -> DNS Zones -> ceg.lan*) vedd fel a belső szervereket (pl. `nas.ceg.lan`, `nyomtato.ceg.lan`).
3. **Első teszt felhasználó létrehozása:** A Web UI-n (*Identity -> Users -> Add*) hozz létre egy normál felhasználót. **Ne az `admin` fiókot használd napi munkára!**
4. **Mentés (Backup):** Ütemezz be rendszeres mentést (a FreeIPA-ban van beépített backup eszköz):
   ```bash
   ipa-backup
   ```
   A mentések a `/var/lib/ipa/backup/` mappába kerülnek. Ezeket érdemes egy külső NAS-ra vagy felhőbe is szinkronizálni.

---

## 7. Gyakori hibák és megoldásuk (Troubleshooting)

* **Hiba:** *`Host name is not resolvable`* vagy *`Invalid hostname`* telepítéskor.
  * **Megoldás:** Ellenőrizd az `/etc/hosts` fájlt. A szerver valódi IP-címének kell szerepelnie a teljes név mellett (`192.168.10.10 ipa01.ceg.lan ipa01`).
* **Hiba:** *`kinit: Clock skew too great`*
  * **Megoldás:** A kliens és a szerver órája eltér. Futtasd a `chronyc makestep` parancsot.
* **Hiba:** A Web UI nem tölt be (`Server not found`).
  * **Megoldás:** A böngészőt futtató gép nem találja az `ipa01.ceg.lan` nevet. Használd a FreeIPA DNS-ét, vagy vedd fel a géped `hosts` fájljába.
* **Telepítés elölről kezdése (ha valami félrement):**
  ```bash
  ipa-server-install --uninstall
  ```