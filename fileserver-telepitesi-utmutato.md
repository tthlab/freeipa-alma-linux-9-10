# Fájlszerver telepítési útmutató
### AlmaLinux 9 + FreeIPA kliens + Samba (SMB) + NFS (opcionális)

> **Verzió:** 1.0 · **Cél:** Működő, FreeIPA-hoz csatlakozott fájlszerver, ahol a dolgozók a FreeIPA-s felhasználónevükkel és jelszavukkal érik el a közös mappákat.
> **Kinek szól:** Rendszergazdai előismeret nélkül is követhető, de a parancsok pontos végrehajtását kéri. Minden lépés után van ellenőrzés.

---

## Tartalomjegyzék

0. [Hogyan használd ezt a dokumentumot](#0-hogyan-használd-ezt-a-dokumentumot)
1. [Előfeltételek és a példa-adatok](#1-előfeltételek-és-a-példa-adatok)
2. [Az operációs rendszer telepítése](#2-az-operációs-rendszer-telepítése)
3. [Hálózat beállítása](#3-hálózat-beállítása)
4. [Alapbeállítások, frissítések](#4-alapbeállítások-frissítések)
5. [Csatlakozás a FreeIPA-hoz](#5-csatlakozás-a-freeipa-hoz)
6. [Tárhely előkészítése (LVM + XFS)](#6-tárhely-előkészítése-lvm--xfs)
7. [Csoportok, mappák és jogosultságok](#7-csoportok-mappák-és-jogosultságok)
8. [SELinux és tűzfal](#8-selinux-és-tűzfal)
9. [Samba telepítése és IPA-integráció](#9-samba-telepítése-és-ipa-integráció)
10. [Megosztások beállítása](#10-megosztások-beállítása)
11. [Ellenőrző lista – a szerver kész-e?](#11-ellenőrző-lista--a-szerver-kész-e)
12. [Kliensek csatlakoztatása](#12-kliensek-csatlakoztatása)
13. [Opcionális: NFS Linux-kliensekhez](#13-opcionális-nfs-linux-kliensekhez)
14. [Mentés](#14-mentés)
15. [Napi és heti karbantartás](#15-napi-és-heti-karbantartás)
16. [Hibaelhárítás](#16-hibaelhárítás)
17. [Jogosultság-kezelés napi használatra](#17-jogosultság-kezelés-napi-használatra)
18. [Függelék: parancsok összefoglalása](#18-függelék-parancsok-összefoglalása)

---

## 0. Hogyan használd ezt a dokumentumot

- A lépéseket **sorrendben** végezd. Egy korábbi lépés kihagyása később nehezen érthető hibákat okoz.
- A kódblokkok parancsait másold be a terminálba. A `$` jelet ne írd be.
- Minden parancs előtt a `sudo` szó azt jelenti, hogy rendszergazdai jogot igényel. A jelszót a rendszer rákérdezéskor kéri.
- A dokumentumban **példa-értékek** szerepelnek (pl. `kkv.lan`, `10.0.0.20`). Ezeket a saját környezetetek értékeire cseréld, a táblázatot az 1. fejezetben használd jegyzetnek.
- Ha egy ellenőrzés nem azt adja, mint amit a leírás ír, **állj meg**, és ne lépj tovább. A hibaelhárítás a 16. fejezetben van.
- A dokumentum tesztelés nélkül készült egy konkrét gépen: a **Samba-IPA integráció (9. fejezet)** és a **parancsok kimenete** verziófüggő lehet. Éles használat előtt próbáld ki tesztgépen.

> **Fontos:** Ez az útmutató feltételezi, hogy a FreeIPA szerver már működik, és van egy rendszergazdai (`admin`) fiókja. A FreeIPA szerver telepítését nem fedi le.

---

## 1. Előfeltételek és a példa-adatok

### 1.1 Amire szükséged lesz

| Elem | Példa-érték (cseréld le!) | Megjegyzés |
|---|---|---|
| FreeIPA szerver neve | `ipa01.kkv.lan` | Teljes név (FQDN) |
| FreeIPA szerver IP-címe | `10.0.0.10` | |
| Új fájlszerver neve | `fs01.kkv.lan` | Teljes név (FQDN), **pontosan így** |
| Fájlszerver IP-címe | `10.0.0.20` | Statikus, fix cím |
| Hálózat | `10.0.0.0/24` | |
| Átjáró (gateway) | `10.0.0.1` | |
| Domain | `kkv.lan` | Kisbetűvel |
| Kerberos realm | `KKV.LAN` | **Nagybetűvel** |
| Windows-os munkacsoport | `KKV` | Windows-os kliensek nevéhez |
| Adattároló lemez | `/dev/sdb` | Az OS lemeztől különböző |
| Rendszergazdai FreeIPA fiók | `admin` | Jelszava a FreeIPA-ban |

### 1.2 Ellenőrzőlista a kezdés előtt

- [ ] A FreeIPA szerver elérhető a hálózaton (`ping ipa01.kkv.lan` a fájlszerver helyén sikeres, később ellenőrizzük).
- [ ] Ismered a FreeIPA `admin` jelszót.
- [ ] A fájlszerver nevére (`fs01`) és IP-címére még nincs más gép a hálózaton.
- [ ] Van egy külön adattároló lemez (`/dev/sdb`) a közös fájlok számára.
- [ ] Van egy USB-s telepítő-pendrive vagy a szerver virtuális gép-konzolja.
- [ ] Van legalább 30 perc időd megszakítás nélkül.

### 1.3 A szerver minimális hardver-igénye (kkv méretben)

- **CPU:** 2 mag
- **RAM:** 4 GB (8 GB ajánlott)
- **OS lemez:** 40 GB
- **Adattároló:** a ténylegesen szükséges kapacitás + 30–40% tartalék. Érdemes RAID1 (tükrözés) a lemezeken.

---

## 2. Az operációs rendszer telepítése

### 2.1 Megfelelő AlmaLinux kiadás kiválasztása

- Használd az **AlmaLinux 9** legfrissebb minor kiadását (9.x, pl. 9.6). Az AlmaLinux 9 a 2032-ig tartó támogatású, a FreeIPA-val kompatibilis, stabil kiadás.
- A telepítőt a hivatalos tükörről töltsd le: `https://repo.almalinux.org/almalinux/9/isos/x86_64/`
- Válaszd a **`AlmaLinux-9.x-x86_64-minimal.iso`** fájlt (nem a `dvd` vagy `boot` változatot), mert kevesebb felesleges csomagot tartalmaz.

### 2.2 A letöltött ISO ellenőrzése

A tükörön a letöltött ISO mellett van egy `CHECKSUM` fájl. Ellenőrizd a letöltött fájl SHA256 ellenőrzőösszegét:

```bash
sha256sum AlmaLinux-9.*-x86_64-minimal.iso
```

Hasonlítsd össze a kimenetben kapott értéket a `CHECKSUM` fájlban lévővel. Ha nem egyezik, **töltsd le újra** a fájlt.

### 2.3 A telepítő lépései

Indítsd a gépet a pendrive-ról vagy az ISO-ból, majd az **Installation Summary** képernyőn:

1. **Language:** magyar vagy angol (a parancsok angolul maradnak).
2. **Time & Date:** Region `Europe`, City `Budapest`.
3. **Keyboard:** `Hungarian` (ha magyar billentyűzetet használtok).
4. **Installation Destination:**
   - Csak az **OS-lemezt** (pl. `/dev/sda`) jelöld ki.
   - **Storage Configuration:** `Automatic`
   - A `Encrypt my data` opció **ne legyen bejelölve** (a szerver újraindításkor kézi jelszó-megadás nélkül kell induljon). Ha titkosítás kell, azt külön, a 14. fejezet szerint oldd meg.
   - **Ne** a második lemezt (`/dev/sdb`) jelöld ki az operációs rendszernek.
5. **Network & Host Name:**
   - **Host name:** `fs01.kkv.lan` (teljes név!)
   - A hálózati kapcsolatot most csak kapcsold be (`ON`), a végleges IP-beállítást a 3. fejezetben végezzük.
6. **Software Selection:**
   - Base Environment: **Server** (grafikus felület nélkül, ha van: `Server` a `Server with GUI` helyett).
   - Add-Ons: nincs szükség rá.
7. **Root Password:** állíts be hosszú, erős jelszót, vagy tiltsd le a root belépést (a rendszergazdai munkát a `sudo`-val végzed).
8. **User Creation:** hozz létre egy **helyi** rendszergazdai felhasználót (pl. `helyi-admin`), és jelöld be a `Make this user administrator` opciót. Ez a FreeIPA-tól független tartalék-belépés.
9. Indítsd el a telepítést, majd a végén **Reboot**.

### 2.4 Első belépés és ellenőrzés

Jelentkezz be a helyi admin fiókkal, majd:

```bash
cat /etc/redhat-release
getenforce
```

**Elvárt eredmény:**
- Az első parancs: `AlmaLinux release 9.x ...`
- A második parancs: `Enforcing`. Ha `Permissive` vagy `Disabled`, a 8. fejezetben javítjuk.

---

## 3. Hálózat beállítása

A fájlszerver **fix IP-címet** kap. A hálózati kártya nevét először keresd meg:

```bash
nmcli device status
nmcli connection show
```

A `nmcli connection show` kimenetében a `NAME` oszlop mutatja a kapcsolat nevét (pl. `System ens160` vagy `ens160`). A következő parancsokban ezt cseréld a saját nevedre, a példában `ens160` szerepel.

### 3.1 Statikus IP és DNS beállítása

```bash
sudo nmcli connection modify "ens160" \
  ipv4.method manual \
  ipv4.addresses 10.0.0.20/24 \
  ipv4.gateway 10.0.0.1 \
  ipv4.dns 10.0.0.10 \
  ipv4.dns-search kkv.lan \
  connection.autoconnect yes

sudo nmcli connection up "ens160"
```

> **Miért a FreeIPA szerver a DNS?** A FreeIPA a belső DNS-t is szolgáltatja. A kliensek nevének feloldásához és a Kerberos működéséhez a fájlszerver DNS-ét az IPA-ra kell állítani.

### 3.2 Hostname véglegesítése

```bash
sudo hostnamectl set-hostname fs01.kkv.lan
hostnamectl
```

Az `Static hostname` sorban `fs01.kkv.lan` kell legyen.

### 3.3 Ellenőrzés

```bash
ip -br address show ens160
ping -c 3 10.0.0.1
dig +short ipa01.kkv.lan
ping -c 3 ipa01.kkv.lan
```

**Elvárt eredmény:**
- Az IP-cím `10.0.0.20/24`.
- A `ping` mindkét célra válaszol.
- A `dig` kimenete: `10.0.0.10`.

Ha bármelyik nem működik, **ne folytasd**: javítsd a 16. fejezet „Hálózat” pontja szerint.

---

## 4. Alapbeállítások, frissítések

### 4.1 Csomagok frissítése és alapeszközök

```bash
sudo dnf update -y
sudo dnf install -y chrony firewalld policycoreutils-python-utils bash-completion vim-enhanced rsync
sudo systemctl enable --now firewalld
```

Ha a frissítés kernelt is hoz, **indítsd újra** a gépet (`sudo reboot`), mielőtt továbbmész.

### 4.2 Időzóna és idő-szinkron

```bash
sudo timedatectl set-timezone Europe/Budapest
timedatectl
```

A `System clock synchronized: yes` sornak `yes`-t kell mutatnia. Ha `no`, a Kerberos-hitelesítés meghiúsul (5 percnél nagyobb időeltérés esetén), ezért ezt most meg kell oldani: a FreeIPA-kliens telepítése beállítja a `chrony`-t az IPA szerver felé, ezért a 5. fejezet után is ellenőrizd.

### 4.3 Rendszer-gazdaság: SSH

Ha SSH-n dolgoztok, a 8. fejezetben a tűzfalon nyisd meg az `ssh` szolgáltatást is. Érdemes a SSH-t csak a belső hálózatból engedni.

---

## 5. Csatlakozás a FreeIPA-hoz

Ettől a lépéstől a fájlszerver a FreeIPA-domain tagja: a dolgozók a FreeIPA-s felhasználóneveikkel és jelszavaikkal léphetnek be.

### 5.1 A kliens csomag telepítése

```bash
sudo dnf install -y freeipa-client
```

### 5.2 A kliens telepítése (interaktív)

```bash
sudo ipa-client-install \
  --domain=kkv.lan \
  --realm=KKV.LAN \
  --server=ipa01.kkv.lan \
  --hostname=fs01.kkv.lan \
  --mkhomedir \
  --principal=admin \
  --password
```

A telepítő a jelszót kéri: add meg a **FreeIPA `admin`** jelszavát.

Kérdésekre:
- Ha a telepítő azt kérdezi, hogy **felülírja-e** a konfigurációt, válaszolj `yes`-szel (csak akkor, ha a gép korábban nem volt domain-tag).
- A `--mkhomedir` opció a bejelentkező felhasználóknak automatikusan létrehozza a home mappát. A fájlszerver esetében ez nem kötelező, de a rendszergazdai belépéseknél hasznos.

**Elvárt végső üzenet:** `Client configuration complete.`

Ha hibát ad, állj meg. A leggyakoribb okok a 16. fejezetben vannak (DNS, idő, tűzfal, az `admin` jelszó).

### 5.3 Ellenőrzés

```bash
# Kerberos-jegy kérése a rendszergazdai fiókkal
kinit admin
klist

# Egy meglévő FreeIPA-felhasználó azonosítása
id kovacs.anna
getent passwd kovacs.anna

# Az IPA szerver elérése
ipa ping
```

**Elvárt eredmény:**
- A `klist` mutatja a `admin@KKV.LAN` jegyet és a lejárati időt.
- Az `id` kiírja a felhasználó UID-jét és csoportjait (pl. `uid=..., groups=...`).
- Az `ipa ping` sikeres választ ad.

> **Megjegyzés:** A `kovacs.anna` példa felhasználó. Cseréld egy valódi FreeIPA-felhasználónévre.

### 5.4 A fájlszerver regisztrációjának ellenőrzése a FreeIPA-ban

```bash
ipa host-show fs01.kkv.lan
```

Itt látszik a gép regisztrált neve és IP-címe. Ha a DNS-rekord hiányzik, adjuk hozzá:

```bash
ipa dnsrecord-add kkv.lan fs01 --a-rec=10.0.0.20
```

---

## 6. Tárhely előkészítése (LVM + XFS)

Az adatok **külön lemezen** legyenek, LVM-mel, XFS fájlrendszerrel. Ez az egyszerű bővíthetőséget és a kvótákat (opcionális) biztosítja.

> **Figyelem:** Az alábbi parancsok **törlik** a `/dev/sdb` lemez tartalmát. Ellenőrizd, hogy a helyes lemezt használod:
> ```bash
> lsblk
> ```

### 6.1 Lemez és LVM létrehozása

```bash
sudo pvcreate /dev/sdb
sudo vgcreate vg_share /dev/sdb
sudo lvcreate -n lv_share -l 100%FREE vg_share
```

### 6.2 XFS fájlrendszer létrehozása

```bash
sudo mkfs.xfs -L share /dev/vg_share/lv_share
```

### 6.3 Csatolási pont és automatikus csatolás

```bash
sudo mkdir -p /srv/share
sudo blkid /dev/vg_share/lv_share
```

A `blkid` kimenetéből másold ki a `UUID="..."` értéket, majd szerkeszd az `/etc/fstab` fájlt:

```bash
sudo vim /etc/fstab
```

A fájl végére add hozzá (a `UUID` értékét cseréld):

```
UUID=ide-írd-a-uuid-t  /srv/share  xfs  defaults,prjquota  0 0
```

A `prjquota` opció a későbbi mappakvóta-kezeléshez kell. Ha nem tervezel kvótát, a `prjquota` maradhat, nem árt.

Csatold és ellenőrizd:

```bash
sudo mount -a
findmnt /srv/share
df -h /srv/share
```

**Elvárt eredmény:** a `findmnt` kimenetében `/srv/share` és `xfs` szerepel.

---

## 7. Csoportok, mappák és jogosultságok

A jogosultságok **FreeIPA-csoportokra** épülnek. A logika: a felhasználót csoportba tesszük a FreeIPA-ban, a csoport pedig a mappához kapcsolódik a fájlszerveren. Így a kilépéskor vagy a munkakör-váltáskor elég a csoporttagságot módosítani.

### 7.1 Csoportok létrehozása a FreeIPA-ban

Ezeket a parancsokat a fájlszerveren futtathatod, az `admin` jeggyel (`kinit admin` után):

```bash
ipa group-add fs-kozos --desc="Közös mappa, minden dolgozó"
ipa group-add fs-penzugy --desc="Pénzügy megosztás"
ipa group-add fs-ertekesites --desc="Értékesítés megosztás"
ipa group-add fs-admin --desc="Fájlszerver rendszergazdák"
```

### 7.2 Felhasználók hozzáadása csoportokhoz

```bash
ipa group-add-member fs-kozos --users=kovacs.anna,nagy.bela
ipa group-add-member fs-penzugy --users=kovacs.anna
ipa group-add-member fs-admin --users=helyi-admin
```

Ellenőrzés:

```bash
ipa group-show fs-penzugy
getent group fs-penzugy
```

> **Tipp:** Ha minden dolgozó a közös mappába tartozik, egy meglévő IPA-csoportot is hozzáadhatsz: `ipa group-add-member fs-kozos --groups=dolgozok`.

### 7.3 Mappaszerkezet létrehozása

```bash
sudo mkdir -p /srv/share/{kozos,penzugy,ertekesites}
```

Ezután a gyökérmappa:

```bash
sudo chown root:root /srv/share
sudo chmod 0755 /srv/share
```

### 7.4 Tulajdonos, csoport és alap-jogosultság

```bash
sudo chgrp fs-kozos /srv/share/kozos
sudo chgrp fs-penzugy /srv/share/penzugy
sudo chgrp fs-ertekesites /srv/share/ertekesites

for d in kozos penzugy ertekesites; do
  sudo chmod 2770 /srv/share/$d
done
```

A `2770` jelentése:
- `2` (SGID): az új fájlok a mappa csoportját örökölik. Ez fontos a csoportos munkához.
- `770`: a tulajdonos és a csoport teljes jogot kap, másoknak semmi.

### 7.5 Rendszergazdai hozzáférés ACL-lel

A `fs-admin` csoport mindenhez hozzáférjen, de a mappa-tulajdonosi csoport ne változzon:

```bash
sudo setfacl -R -m g:fs-admin:rwx /srv/share
sudo setfacl -R -d -m g:fs-admin:rwx /srv/share
```

A `-d` (default) ACL az **új** fájlokra és mappákra is érvényes lesz.

### 7.6 Hozzáférés ellenőrzése

```bash
getfacl /srv/share/penzugy
ls -ld /srv/share/*
```

**Elvárt eredmény:** a `penzugy` mappa csoportja `fs-penzugy`, jogai `drwxrws---`, és az ACL-ben szerepel a `fs-admin`.

---

## 8. SELinux és tűzfal

Az AlmaLinux alapértelmezetten **SELinux Enforcing** módban fut, ez a biztonság része. A `/srv/share` alapértelmezetten nem Samba-megosztásnak számít, ezért a fájlkontextust be kell állítani.

### 8.1 SELinux kontext beállítása

```bash
sudo semanage fcontext -a -t samba_share_t "/srv/share(/.*)?"
sudo restorecon -Rv /srv/share
```

A `restorecon` kimenetében a `Relabeled` sorok szerepelnek. A későbbi új mappáknál is ez a kontext lesz érvényes.

Ha SELinux-hibát látsz a naplóban (`ausearch -m avc -ts recent`), ellenőrizd ezt a lépést.

### 8.2 Tűzfal beállítása

```bash
sudo firewall-cmd --permanent --add-service=samba
sudo firewall-cmd --reload
sudo firewall-cmd --list-services
```

A `samba` szolgáltatás a 139/445 TCP és az UDP 137/138 portokat nyitja meg. Ha NFS-t is használtok (13. fejezet), add hozzá: `--add-service=nfs`.

> **Csak a belső hálózatból:** Ha a fájlszerver csak a belső hálózatról érhető el, érdemes a tűzfalon forrás-IP-t is korlátozni:
> ```bash
> sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.0/24" service name="samba" accept'
> sudo firewall-cmd --permanent --remove-service=samba
> sudo firewall-cmd --reload
> ```
> Ezt csak akkor futtasd, ha biztos vagy abban, hogy a kliensek a `10.0.0.0/24` tartományból érkeznek.

---

## 9. Samba telepítése és IPA-integráció

A Samba adja a Windows- és macOS-kompatibilis fájlmegosztást (SMB protokoll). A FreeIPA-s felhasználók a saját jelszavukkal lépnek be.

### 9.1 Csomagok telepítése

```bash
sudo dnf install -y samba samba-common-tools samba-client ipa-client-samba
```

### 9.2 IPA-integráció (Samba szolgáltatás regisztrálása)

A FreeIPA-hoz kapcsolódó Samba-beállítást az `ipa-client-samba` csomag végzi. Az eszköz rendszergazdai jegyet kér, ezért előbb ellenőrizd:

```bash
klist
```

Ha nincs érvényes jegy, futtasd újra: `kinit admin`.

Ezután:

```bash
sudo ipa-client-samba
```

> **Figyelem:** Az `ipa-client-samba` parancs működése verziófüggő. Ha a parancs nem létezik vagy más paramétert kér, nézd meg a súgót:
> ```bash
> man ipa-client-samba
> ```
> A lényeg: a parancs létrehozza a fájlszerver Samba-szolgáltatáshoz tartozó FreeIPA-regisztrációt és a kulcstáblát (keytab), amelyet a Samba a jelszó-ellenőrzéshez használ. Ha a súgó szerint más paraméter kell, azt használd.

### 9.3 Alap smb.conf és az IPA-tól kapott beállítások

Az `ipa-client-samba` futása után az `/etc/samba/smb.conf` fájl tartalmaz IPA-specifikus részeket. **Ne töröld őket.** Ellenőrizd a meglévő fájlt:

```bash
sudo cat /etc/samba/smb.conf
```

Az alapbeállítások megnyitása:

```bash
sudo cp -a /etc/samba/smb.conf /etc/samba/smb.conf.eredeti
sudo vim /etc/samba/smb.conf
```

A `[global]` szakaszba add hozzá vagy ellenőrizd a következőket (az `ipa-client-samba` által már beállított sorokat ne írd felül):

```ini
[global]
   workgroup = KKV
   netbios name = FS01
   server string = Fájlszerver
   realm = KKV.LAN
   security = user

   # Hozzáférés és nyelv
   unix charset = UTF-8
   dos charset = CP850

   # Modern protokoll: SMB 2.1 felett
   server min protocol = SMB2_10
   client min protocol = SMB2_10

   # Windows-os ACL és attribútum-kompatibilitás
   vfs objects = acl_xattr
   map acl inherit = yes
   store dos attributes = yes
   inherit acls = yes

   # Naplózás
   log file = /var/log/samba/log.%m
   max log size = 5000
   logging = file
```

> **A `security = user` sor** fontos: a belépés a FreeIPA-s felhasználó nevével és jelszavával történik, nem helyi Unix-fiókkal.

### 9.4 Konfiguráció ellenőrzése

```bash
testparm -s
```

A `testparm` jelzi a hibás sorokat. Ha `Loaded services file OK.` a kimenet, a konfiguráció szintaktikailag rendben van.

### 9.5 Samba szolgáltatás indítása

```bash
sudo systemctl enable --now smb nmb
sudo systemctl status smb --no-pager
```

**Elvárt eredmény:** `active (running)`.

### 9.6 Fontos: a Samba-jelszó és a FreeIPA-jelszó

A Samba-belépéshez a FreeIPA-ban tárolt, Windows-kompatibilis jelszó-kivonat (NT hash) kell. Ez **a felhasználó következő jelszó-változtatásakor** jön létre. Ha egy dolgozó nem tud belépni a Samba-megosztásba a helyes jelszóval:

1. Kérd meg, hogy a FreeIPA webes felületén (`https://ipa01.kkv.lan`) **változtassa meg a jelszavát**.
2. Az új jelszóval próbálkozzon.

---

## 10. Megosztások beállítása

A megosztásokat az `/etc/samba/smb.conf` fájl végére írjuk. Minden megosztás egy-egy FreeIPA-csoporthoz tartozik.

### 10.1 A megosztások definíciója

Nyisd meg a fájlt, és a végére add hozzá:

```bash
sudo vim /etc/samba/smb.conf
```

```ini
[kozos]
   comment = Közös mappa
   path = /srv/share/kozos
   valid users = @fs-kozos
   read only = no
   browseable = yes
   create mask = 0660
   directory mask = 2770
   inherit permissions = yes

[penzugy]
   comment = Pénzügy
   path = /srv/share/penzugy
   valid users = @fs-penzugy @fs-admin
   read only = no
   browseable = yes
   create mask = 0660
   directory mask = 2770
   inherit permissions = yes

[ertekesites]
   comment = Értékesítés
   path = /srv/share/ertekesites
   valid users = @fs-ertekesites @fs-admin
   read only = no
   browseable = yes
   create mask = 0660
   directory mask = 2770
   inherit permissions = yes
```

**Magyarázat:**
- `valid users = @fs-penzugy`: csak a `fs-penzugy` csoport tagjai látják és érik el a megosztást. A `@` jelzi, hogy csoportról van szó.
- `create mask` / `directory mask`: az új fájlok és mappák jogai. Ezek összhangban vannak a 7. fejezetben beállított jogokkal.
- `browseable = yes`: a megosztás látszik a hálózati környezetben. Ha el akarod rejteni, `no`-ra állítsd: ilyenkor csak a pontos `\\fs01\penzugy` címen érhető el.

### 10.2 Konfiguráció ellenőrzése és újratöltés

```bash
testparm -s
sudo systemctl reload smb
```

### 10.3 Tesztelés a szerveren

```bash
smbclient -L //fs01.kkv.lan -U kovacs.anna
```

Ellenőrizd a jelszó kérésekor, hogy a dolgozó jelszavát adod meg. A megjelenő listában a `kozos`, `penzugy` stb. szerepel, ha a felhasználó csoportjában benne van.

Kapcsolódás és írás-teszt:

```bash
smbclient //fs01.kkv.lan/kozos -U kovacs.anna
smb: \> put /etc/hostname teszt.txt
smb: \> ls
smb: \> rm teszt.txt
smb: \> exit
```

---

## 11. Ellenőrző lista – a szerver kész-e?

Mielőtt a kollégáknak átadod, menj végig a listán:

### Alap
- [ ] `cat /etc/redhat-release` → AlmaLinux 9.x
- [ ] `getenforce` → `Enforcing`
- [ ] `hostnamectl` → statikus név `fs01.kkv.lan`
- [ ] `timedatectl` → `System clock synchronized: yes`

### Hálózat
- [ ] `ip -br address` → `10.0.0.20/24`
- [ ] `dig +short ipa01.kkv.lan` → `10.0.0.10`
- [ ] `ping -c 3 ipa01.kkv.lan` → sikeres

### FreeIPA
- [ ] `kinit admin && klist` → sikeres jegy
- [ ] `id kovacs.anna` → a dolgozó csoportjai látszanak
- [ ] `ipa host-show fs01.kkv.lan` → a gép regisztrálva van

### Tárhely és jogosultság
- [ ] `findmnt /srv/share` → `xfs`, `prjquota` opcióval
- [ ] `ls -ld /srv/share/*` → `drwxrws---` csoport-tulajdonnal
- [ ] `getfacl /srv/share/penzugy` → szerepel a `fs-admin`

### Samba
- [ ] `testparm -s` → `Loaded services file OK.`
- [ ] `systemctl status smb` → `active (running)`
- [ ] `smbclient -L //fs01.kkv.lan -U <valódi-user>` → listázza a megosztásokat
- [ ] Teszt-felhasználó tud írni a `kozos` mappába
- [ ] Olyan felhasználó, aki **nincs** a `fs-penzugy` csoportban, **nem** látja a `penzugy` megosztást

### Újraindítás-teszt
- [ ] `sudo reboot` után minden szolgáltatás fut (`systemctl is-active smb nmb firewalld`)
- [ ] A megosztások a reboot után is elérhetők

---

## 12. Kliensek csatlakoztatása

A dolgozóknak adj egy rövid, nyomtatható útmutatót (az alábbi rész alapján).

### 12.1 Windows 10 / 11

Megosztás csatlakoztatása hálózati meghajtóként:

1. Nyisd meg a **Fájlkezelőt** (Windows + E).
2. Bal oldalon kattints a **Ez a gép** (This PC) elemre, majd felül: **Számítógép → Hálózati meghajtó csatlakoztatása** (Map network drive).
3. Meghajtó: válassz egy szabad betűt (pl. `Z:`).
4. Mappa: `\\fs01.kkv.lan\kozos` (vagy `\\fs01.kkv.lan\penzugy`).
5. Jelöld be a **Csatlakozás újra bejelentkezéskor** (Reconnect at sign-in) opciót.
6. Kattints a **Más hitelesítő adatok megadása** (Connect using different credentials) linkre, ha kéri.
7. Felhasználónév: **`kovacs.anna`** (csak a FreeIPA-s felhasználónév, domain nélkül). Jelszó: a FreeIPA-s jelszó.

Ha a Windows nem enged belépni:
- Próbáld így: `KKV\kovacs.anna` felhasználónévvel.
- Ha a jelszó nem működik, lásd a 9.6 fejezetet (jelszó-változtatás).

### 12.2 Linux-kliens (Fedora, AlmaLinux, Ubuntu)

Telepítés:

```bash
sudo dnf install -y cifs-utils   # Fedora/AlmaLinux
# sudo apt install -y cifs-utils # Ubuntu/Debian
```

Próba-csatlakozás:

```bash
sudo mkdir -p /mnt/kozos
sudo mount -t cifs //fs01.kkv.lan/kozos /mnt/kozos -o username=kovacs.anna,vers=3.0
```

Tartós (automatikus) csatolás a `/etc/fstab` fájlban: a jelszót külön fájlban tárold, ne az fstab-ban.

```bash
sudo mkdir -p /etc/samba/creds
sudo sh -c 'printf "username=kovacs.anna\npassword=JELSZO\n" > /etc/samba/creds/kovacs.anna'
sudo chmod 600 /etc/samba/creds/kovacs.anna
```

Az `/etc/fstab`-ba:

```
//fs01.kkv.lan/kozos  /mnt/kozos  cifs  credentials=/etc/samba/creds/kovacs.anna,vers=3.0,_netdev  0 0
```

> **Biztonsági megjegyzés:** A jelszót tartalmazó fájlt csak rendszergazda olvashatja. Multi-user gépen ne használj tartós jelszó-fájlt, inkább Kerberos-jegyet (13. fejezet).

### 12.3 macOS

1. A **Finder**-ben: **Ugrás → Kapcsolódás szerverhez** (⌘K).
2. Cím: `smb://fs01.kkv.lan/kozos`.
3. Felhasználónév: `kovacs.anna`, jelszó: a FreeIPA jelszó.

---

## 13. Opcionális: NFS Linux-kliensekhez

Ha a dolgozók többsége Linux-os gépet használ, az NFS a természetesebb választás. Az NFS-t **Kerberos** (`sec=krb5p`) hitelesítéssel ajánlott beállítani, így nincs szükség külön jelszóra.

### 13.1 Csomagok és szolgáltatások

```bash
sudo dnf install -y nfs-utils gssproxy
sudo systemctl enable --now nfs-server gssproxy
sudo firewall-cmd --permanent --add-service=nfs
sudo firewall-cmd --reload
```

### 13.2 NFS szolgáltatás kulcstáblája (keytab)

```bash
kinit admin
ipa service-add nfs/fs01.kkv.lan
sudo ipa-getkeytab -s ipa01.kkv.lan -p nfs/fs01.kkv.lan -k /etc/krb5.keytab
```

Ellenőrzés:

```bash
sudo klist -k /etc/krb5.keytab | grep nfs
```

### 13.3 Exportálás

Szerkeszd az `/etc/exports` fájlt:

```bash
sudo vim /etc/exports
```

```
/srv/share/kozos   10.0.0.0/24(rw,sec=krb5p,sync,no_subtree_check)
/srv/share/penzugy 10.0.0.0/24(rw,sec=krb5p,sync,no_subtree_check)
```

Alkalmazás:

```bash
sudo exportfs -ra
sudo exportfs -v
```

### 13.4 Kliens oldali csatolás (Kerberos-jeggyel)

```bash
kinit kovacs.anna
sudo mount -t nfs4 -o sec=krb5p fs01.kkv.lan:/srv/share/kozos /mnt/kozos
```

> **Megjegyzés:** A `sec=krb5p` a legszigorúbb (titkosított) mód. Kisebb hálózatban `sec=krb5` is elfogadható, a titkosítás nélkül gyorsabb.

---

## 14. Mentés

**Egy fájlszerver mentés nélkül nem szerver, hanem kockázat.** A mentést a telepítés részeként kell kezelni, nem utólag.

### 14.1 Elv: 3-2-1 szabály

- **3** példány az adatokból
- **2** különböző adathordozón
- **1** példány más helyszínen (vagy más, hálózaton kívüli eszközön)

### 14.2 Egyszerű napi mentés `rsync`-kel egy másik gépre

Feltételezzük, hogy a mentő-gép a `backup01.kkv.lan`, és van SSH-kulcsos belépés.

Mentési könyvtár és kulcs:

```bash
sudo ssh-keygen -t ed25519 -f /root/.ssh/backup_key -N ""
sudo ssh-copy-id -i /root/.ssh/backup_key.pub backup@backup01.kkv.lan
```

Mentő-szkript:

```bash
sudo vim /usr/local/sbin/fs-backup.sh
```

```bash
#!/bin/bash
set -euo pipefail

SRC="/srv/share/"
DEST="backup@backup01.kkv.lan:/srv/backup/fs01/"
LOG="/var/log/fs-backup.log"

echo "=== Mentés indul: $(date '+%F %T') ===" >> "$LOG"
rsync -aHAX --delete --numeric-ids \
  -e "ssh -i /root/.ssh/backup_key" \
  "$SRC" "$DEST" >> "$LOG" 2>&1
echo "=== Mentés kész: $(date '+%F %T') ===" >> "$LOG"
```

Jogosultság és ütemezés (systemd timer helyett egyszerű cron):

```bash
sudo chmod 750 /usr/local/sbin/fs-backup.sh
sudo sh -c 'echo "30 1 * * * root /usr/local/sbin/fs-backup.sh" > /etc/cron.d/fs-backup'
```

Minden nap 01:30-kor fut.

### 14.3 Visszaállítás tesztelése

A mentés csak akkor ér valamit, ha **működik a visszaállítás**. Havonta egyszer próbáld ki:

```bash
rsync -aHAX backup@backup01.kkv.lan:/srv/backup/fs01/kozos/valami.txt /tmp/teszt/
```

> **Megjegyzés:** Az `rsync --delete` a célon törli azt, ami a forrásban már nincs. Ezért fontos, hogy a mentésben **ne** a mentett gépen írjuk felül a fájlokat. Ha a dolgozó véletlenül töröl egy fájlt, a mentésből csak akkor tudod visszahozni, ha a mentés előtt is megvan. Ha ez kritikus, használj `restic`-et vagy `rsnapshot`-ot (verziózott mentés).

### 14.4 Titkosítás (opcionális)

Ha az adatok érzékenyek, a LUKS-titkosítás a telepítésnél a legegyszerűbb. Utólagos titkosítás komoly munka, és újraindításkor jelszó-kérést igényel (ami távolról nehezebb).

---

## 15. Napi és heti karbantartás

### 15.1 Napi (automatikus)
- Mentés fut (14. fejezet).
- A Samba-napló átnézése hibáknál.

### 15.2 Heti (kézi, 5 perc)

```bash
df -h /srv/share
systemctl is-active smb nmb firewalld chronyd
sudo journalctl -p err --since "-7 day" --no-pager | tail -50
```

### 15.3 Havi

```bash
sudo dnf update -y
sudo reboot   # ha kernel frissült
```

Javasolt: az `dnf-automatic` csomag bekapcsolása biztonsági frissítésekhez:

```bash
sudo dnf install -y dnf-automatic
sudo sed -i 's/^apply_updates = no/apply_updates = yes/' /etc/dnf/automatic.conf
sudo systemctl enable --now dnf-automatic.timer
```

### 15.4 Tárhely-figyelés

Ha a `df -h` 85% fölé megy, időben bővítsd az LVM-et:

```bash
sudo lvextend -r -l +100%FREE /dev/vg_share/lv_share
```

---

## 16. Hibaelhárítás

A táblázat a leggyakoribb problémákat és a megoldásaikat tartalmazza. Mindig **ebben a sorrendben** ellenőrizd: hálózat → DNS → idő → Kerberos → Samba → jogosultság.

| Tünet | Valószínű ok | Ellenőrzés | Megoldás |
|---|---|---|---|
| `ipa-client-install` hibát ad: „Failed to resolve” | DNS nem az IPA szerver | `cat /etc/resolv.conf`, `dig ipa01.kkv.lan` | Állítsd a DNS-t `10.0.0.10`-re (3. fejezet) |
| `ipa-client-install`: „clock skew” / időeltérés | Időszinkron hiányzik | `timedatectl`, `chronyc tracking` | `sudo systemctl restart chronyd`, majd újra próbálkozz |
| `kinit admin` sikertelen | Hibás jelszó vagy lejárt fiók | `ipa ping` | Ellenőrizd a jelszót; a FreeIPA webes felületén nézd meg az `admin` fiókot |
| `id kovacs.anna` nem ad kimenetet | SSSD nem fut vagy nincs cache | `systemctl status sssd` | `sudo systemctl restart sssd`, `sudo sss_cache -E` |
| Windows: „Hozzáférés megtagadva” | Nincs a csoportban, vagy rossz jelszó | `ipa group-show fs-penzugy` | Adj csoporttagságot, vagy kérd a jelszó-változtatást (9.6) |
| Windows: „Hibás felhasználónév vagy jelszó” | Samba-jelszó (NT hash) hiányzik | Próbálj `kovacs.anna` és `KKV\kovacs.anna` változatot | Jelszó-változtatás a FreeIPA webes felületén |
| `smbclient -L` nem listáz | Samba nem fut vagy tűzfal | `systemctl status smb`, `firewall-cmd --list-services` | Indítsd a `smb`-t, nyisd a `samba` szolgáltatást |
| Írás sikertelen: „Permission denied” (a mappa jó) | SELinux kontext hiányzik | `ls -Z /srv/share` | `sudo restorecon -Rv /srv/share` (8.1) |
| Írás sikertelen, a csoport jó | ACL vagy `create mask` szűk | `getfacl`, `testparm -s` | Ellenőrizd a 7.4–7.5 lépéseket |
| Új fájl nem a csoport nevén jön létre | SGID hiányzik | `ls -ld /srv/share/kozos` | `sudo chmod g+s /srv/share/kozos` |
| Reboot után a megosztás nincs meg | Lemez nem csatolódik | `findmnt /srv/share` | Ellenőrizd az `/etc/fstab` UUID-jét |
| NFS: „access denied” | Kerberos-jegy hiányzik a kliensen | `klist` | `kinit <user>`, majd újra csatolás |

### 16.1 Hasznos naplófájlok

```bash
sudo journalctl -u smb -u nmb --since "-1 hour" --no-pager
sudo tail -100 /var/log/samba/log.smbd
sudo journalctl -u sssd --since "-1 hour" --no-pager
sudo ausearch -m avc -ts recent        # SELinux
```

### 16.2 Gyors diagnosztika-szkript

```bash
#!/bin/bash
echo "== Gép ==" && hostnamectl --static
echo "== IP ==" && ip -br address show
echo "== DNS IPA ==" && dig +short ipa01.kkv.lan
echo "== Idő ==" && timedatectl | grep synchronized
echo "== Kerberos ==" && klist 2>/dev/null | head -3 || echo "nincs jegy"
echo "== SSSD ==" && systemctl is-active sssd
echo "== Samba ==" && systemctl is-active smb nmb
echo "== Tűzfal ==" && firewall-cmd --list-services
echo "== Tárhely ==" && df -h /srv/share
```

---

## 17. Jogosultság-kezelés napi használatra

Ez a fejezet a rendszergazdáknak szól, a napi munkára.

### 17.1 Új dolgozó hozzáadása

```bash
kinit admin
ipa user-add kovacs.anna --first=Anna --last=Kovács --email=anna.kovacs@kkv.lan
ipa group-add-member fs-kozos --users=kovacs.anna
ipa group-add-member fs-penzugy --users=kovacs.anna
```

Az új felhasználó **első belépéskor jelszót kell, hogy változtasson** (FreeIPA alapbeállítás). Ezt utána a Samba-jelszó is követi.

### 17.2 Dolgozó kilépése

```bash
ipa user-disable kovacs.anna
```

A fiók letiltása azonnal megszünteti a belépést minden szolgáltatásnál (Samba, NFS, gépek). Az adatok maradnak.

### 17.3 Csoport-tagság módosítása (munkakör-váltás)

```bash
ipa group-remove-member fs-penzugy --users=kovacs.anna
ipa group-add-member fs-ertekesites --users=kovacs.anna
```

A változás a következő belépéskor lép életbe. Azonnal érvényesítéshez: a felhasználó jelentkezzen ki és be újra.

### 17.4 Felhasználó jelszavának visszaállítása

```bash
ipa passwd kovacs.anna
```

Ezután a felhasználó az első belépésnél új jelszót kell megadjon.

---

## 18. Függelék: parancsok összefoglalása

### Telepítés gyorsan (csak a parancsok, magyarázat nélkül)

```bash
# 2. Telepítés után, 3. Hálózat
sudo nmcli connection modify "ens160" ipv4.method manual ipv4.addresses 10.0.0.20/24 ipv4.gateway 10.0.0.1 ipv4.dns 10.0.0.10 ipv4.dns-search kkv.lan
sudo nmcli connection up "ens160"
sudo hostnamectl set-hostname fs01.kkv.lan

# 4. Alap
sudo dnf update -y && sudo reboot
sudo dnf install -y chrony firewalld policycoreutils-python-utils vim-enhanced rsync
sudo systemctl enable --now firewalld
sudo timedatectl set-timezone Europe/Budapest

# 5. FreeIPA
sudo dnf install -y freeipa-client
sudo ipa-client-install --domain=kkv.lan --realm=KKV.LAN --server=ipa01.kkv.lan --hostname=fs01.kkv.lan --mkhomedir --principal=admin --password

# 6. Tárhely
sudo pvcreate /dev/sdb && sudo vgcreate vg_share /dev/sdb && sudo lvcreate -n lv_share -l 100%FREE vg_share
sudo mkfs.xfs -L share /dev/vg_share/lv_share
sudo mkdir -p /srv/share && sudo blkid /dev/vg_share/lv_share   # UUID -> /etc/fstab (prjquota)
sudo mount -a

# 7. Csoportok, mappák
kinit admin
ipa group-add fs-kozos; ipa group-add fs-penzugy; ipa group-add fs-ertekesites; ipa group-add fs-admin
sudo mkdir -p /srv/share/{kozos,penzugy,ertekesites}
sudo chgrp fs-kozos /srv/share/kozos; sudo chgrp fs-penzugy /srv/share/penzugy; sudo chgrp fs-ertekesites /srv/share/ertekesites
sudo chmod 2770 /srv/share/{kozos,penzugy,ertekesites}
sudo setfacl -R -m g:fs-admin:rwx,d:g:fs-admin:rwx /srv/share

# 8. SELinux, tűzfal
sudo semanage fcontext -a -t samba_share_t "/srv/share(/.*)?" && sudo restorecon -Rv /srv/share
sudo firewall-cmd --permanent --add-service=samba && sudo firewall-cmd --reload

# 9–10. Samba
sudo dnf install -y samba samba-common-tools samba-client ipa-client-samba
sudo ipa-client-samba
sudo vim /etc/samba/smb.conf          # [global] + megosztások (9.3, 10.1)
testparm -s
sudo systemctl enable --now smb nmb
```

---

**Vége.** Ha a 11. fejezet ellenőrző listája minden pontján zöld, a fájlszerver készen áll a használatra.

> *A dokumentum frissítése: amikor változik a környezet (IP, domain, csoportnevek, AlmaLinux kiadás), a 1. fejezet táblázatát és a parancsokat frissítsd, és a verziószámot növeld.*
