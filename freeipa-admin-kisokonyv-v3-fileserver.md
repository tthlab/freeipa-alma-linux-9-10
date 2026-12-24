# FreeIPA + fájlszerver – adminisztrátori kisokönyv (v3.0)

> **Kinek szól:** a rendszergazdáknak, akik a FreeIPA mellett a fájlszervert is üzemeltetik.
> **Előző részek:** v1.0 (parancssor), v2.0 (grafikus felület, sudo, HBAC). Ezek ismerete feltételezett.
> **Verzió:** 3.0 · **Dátum:** 2026-12-24
>
> Példanevek: domain `example.com`, IPA-szerver `ipa01.example.com`, fájlszerver `fs01.example.com`.
> A fájlszerver Rocky Linux / RHEL 9 környezetet feltételez. Más disztribúciónál a csomagnevek eltérhetnek.

---

## Tartalomjegyzék

1. [A cél és a szemlélet](#1-a-cél-és-a-szemlélet)
2. [Architektúra](#2-architektúra)
3. [Mappaszerkezet és jogok](#3-mappaszerkezet-és-jogok)
4. [Előkészítés: fájlszerver a FreeIPA-hoz](#4-előkészítés-fájlszerver-a-freeipa-hoz)
5. [Tárolás: XFS és kvóta](#5-tárolás-xfs-és-kvóta)
6. [Könyvtárak létrehozása](#6-könyvtárak-létrehozása)
7. [NFS export Kerberos-szal](#7-nfs-export-kerberos-szal)
8. [Kliens: automount a FreeIPA-ból](#8-kliens-automount-a-freeipa-ból)
9. [Felhasználók automatikus kiszolgálása (/drive)](#9-felhasználók-automatikus-kiszolgálása-drive)
10. [Közös mappák (/projects, /iroda)](#10-közös-mappák-projects-iroda)
11. [Napi receptek](#11-napi-receptek)
12. [Kvóta-figyelés és riasztás](#12-kvóta-figyelés-és-riasztás)
13. [Mentés és helyreállítás](#13-mentés-és-helyreállítás)
14. [Windows-kliensek (Samba)](#14-windows-kliensek-samba)
15. [Verziókövetés és dokumentálás](#15-verziókövetés-és-dokumentálás)
16. [Hibaelhárítás](#16-hibaelhárítás)
17. [Ellenőrzőlisták](#17-ellenőrzőlisták)

---

## 1. A cél és a szemlélet

### 1.1 Mit kapnak a felhasználók

| Név | Útvonal kliensen | Ki látja | Kvóta | Mire való |
|---|---|---|---|---|
| **Saját mappa** | `/drive/<login>` | Csak a tulajdonos | 15 GB / fő | Munkafájlok, saját mentés |
| **Közös mappa** | `/projects` | Minden dolgozó | 500 GB (összesen) | Cégszintű anyagok |
| **Csoportmappa** | `/iroda/<csoport>` | A csoport tagjai | 100 GB / csoport | Iroda- vagy csapatanyagok |

A legfontosabb a **`/drive`**: ez a felhasználó saját, távoli mappája. Ide dolgozzon, innen legyen elérhető bármelyik gépről.

### 1.2 Szemlélet (ugyanaz, mint eddig)

1. **Jogot csoportnak adunk, felhasználónak nem.** Az `/iroda/*` és `/projects` jogai csoporttagságon múlnak.
2. **Minimum jog.** A `/drive` mappák másnak nem láthatók, még adminnak sem a tartalma.
3. **Minden változtatás ticketben van.** A naplóba bekerül a dátum, az ok és a ticket-szám.
4. **A FreeIPA az igazság forrása.** Ki él, ki kié a csoport, mi a jog: mindez az IPA-ban van. A fájlszerver csak ezt követi.

### 1.3 Két fontos előzetes döntés

- **Az adatvédelem:** a `/drive` tartalmát az admin nem olvashatja. Ezt a jogok szintjén (0700) és a naplózási szabályok szintjén is biztosítjuk. A kvóta kezeléséhez nem kell belenézni a fájlokba.
- **Titkosítás:** a forgalmat `sec=krb5p` móddal titkosítjuk (lásd 7. fejezet). Lassabb valamennyire, de a hálózaton nem olvasható.

---

## 2. Architektúra

```
              ┌────────────────────────┐
              │   FreeIPA (ipa01)      │
              │  - users, groups       │
              │  - Kerberos (KDC)      │
              │  - automount térképek  │
              │  - sudo / HBAC         │
              └──────────┬─────────────┘
                         │ azonosítás + csoportok
        ┌────────────────┼────────────────────┐
        ▼                ▼                    ▼
┌──────────────┐  ┌──────────────┐    ┌──────────────────┐
│ fs01 (NFS)   │  │ munkaállomás │    │ munkaállomás      │
│ /srv/share   │◄─┤ automount    │    │ automount         │
│ XFS + kvóta  │  │ /drive/..    │    │ /projects         │
└──────────────┘  └──────────────┘    └──────────────────┘
```

**Kulcs:** a kliens a bejelentkező felhasználó Kerberos-jegyével éri el a fájlszervert. Nincs külön jelszó a megosztáshoz.

---

## 3. Mappaszerkezet és jogok

### 3.1 Könyvtárfa a fájlszerveren

```
/srv/share/
├── drive/                  ← minden felhasználó saját mappája
│   ├── jkovacs/            (0700, tulajdonos: jkovacs, kvóta 15 GB)
│   └── pnagy/              (0700, tulajdonos: pnagy, kvóta 15 GB)
├── projects/               ← közös mappa (2770, csoport: dolgozok, kvóta 500 GB)
└── iroda/                  ← csoportmappák
    ├── web-ops/            (2770, csoport: web-ops, kvóta 100 GB)
    └── penzugy/            (2770, csoport: penzugy, kvóta 100 GB)
```

### 3.2 Miért így?

- **`/drive/<login>` 0700:** csak a tulajdonos éri el. A csoport és mások semmit nem látnak.
- **`2770` (SGID):** az új fájl automatikusan a mappa csoportjába kerül. Így a csapatnak nem kell fájlonként jogot állítani.
- **Default ACL:** az új almappák is megőrzik a csoport jogait. Ezt a `setfacl -d` adja.

### 3.3 Jogosultsági mátrix

| Mappa | Tulajdonos | Csoport | Mód | Default ACL | Tag olvas | Tag ír | Admin |
|---|---|---|---|---|---|---|---|
| `/drive/<login>` | login | login | `0700` | nincs | csak tulajdonos | csak tulajdonos | csak kvóta, tartalom nem |
| `/projects` | root | `dolgozok` | `2770` | `g:dolgozok:rwx` | igen | igen | igen |
| `/iroda/<csoport>` | root | `<csoport>` | `2770` | `g:<csoport>:rwx` | igen | igen | nem, csak ha tagja |

**Szabály:** az `admins` csoport **nem** kap olvasási jogot a `/drive` mappákra. A kvótához root jog kell, de a tartalom nem kell hozzá.

### 3.4 Csoportok a FreeIPA-ban

Ezek a csoportok **POSIX** típusúak legyenek (a fájljogokhoz GID kell), nem non-POSIX:

| Csoport | Tartalom | Megjegyzés |
|---|---|---|
| `dolgozok` | Minden munkatárs | A `/projects` mappa jogához |
| `web-ops`, `penzugy`, … | Iroda- vagy csapatcsoportok | Egy-egy `/iroda/…` mappa |

Létrehozás (v2 szerinti GUI, most **POSIX** mezővel):

1. **Identity → User Groups → Add**
2. **Group name:** `penzugy`
3. **Description:** `Pénzügyi iroda – TICKET-201`
4. **Non-POSIX** jelölőt **ne** pipáld be.
5. **Add**

---

## 4. Előkészítés: fájlszerver a FreeIPA-hoz

### 4.1 Gép regisztrálása az IPA-ba

A fájlszerver telepítése után (minimális, dedikált gép):

```bash
sudo dnf install -y ipa-client
sudo ipa-client-install --mkhomedir --domain=example.com --realm=EXAMPLE.COM \
  --server=ipa01.example.com --principal=jkovacs-adm
```

A parancs kéri az admin jelszavát. Sikeres futás után a gép megjelenik az IPA-ban: **Identity → Hosts**.

### 4.2 Gép csoportba sorolása

1. **Identity → Host Groups → hg-fileservers** (ha nincs, hozd létre: **Add**, név `hg-fileservers`)
2. **Members → Hosts → Add** → `fs01.example.com`
3. **Save**

### 4.3 NFS-szolgáltatás principal az IPA-ban

A fájlszervernek saját Kerberos-azonosítója kell legyen (`nfs/…`):

```bash
# az IPA-ban (admin munkaállomásról)
ipa service-add nfs/fs01.example.com
```

Vagy a GUI-n: **Identity → Services → Add** → **Service:** `nfs`, **Host:** `fs01.example.com`.

Kulcs letöltése a fájlszerveren:

```bash
sudo ipa-getkeytab -s ipa01.example.com \
  -p nfs/fs01.example.com -k /etc/krb5.keytab
```

Ellenőrzés:

```bash
sudo klist -k /etc/krb5.keytab | grep nfs
```

### 4.4 Csomagok és szolgáltatások

```bash
sudo dnf install -y nfs-utils gssproxy xfsprogs
sudo systemctl enable --now gssproxy nfs-server
```

Ha a `gssproxy` a gépen nem indul, a Kerberos-os NFS nem működik. Ellenőrzés: `systemctl status gssproxy`.

---

## 5. Tárolás: XFS és kvóta

A fájlszintű kvótát **XFS projekt-kvótával** oldjuk meg. Ez könyvtárfa-alapú, nem felhasználó-alapú, ezért a `/drive/<login>` és a `/iroda/<csoport>` mappákra is ugyanúgy működik.

### 5.1 Fájlrendszer előkészítése

A `/srv/share` külön diszken vagy LVM-kötetként legyen. Példa (a `/dev/sdb` egy új lemez):

```bash
sudo mkfs.xfs /dev/sdb1
sudo mkdir -p /srv/share
```

`/etc/fstab` sor (a `prjquota` a fontos):

```
UUID=xxxx-xxxx  /srv/share  xfs  defaults,prjquota  0 0
```

Csatolás és ellenőrzés:

```bash
sudo mount -a
mount | grep /srv/share        # látnod kell: prjquota
```

**Figyelem:** a `prjquota` opció nélkül a kvóta nem működik. Ha utólag adod hozzá, újracsatolás kell.

### 5.2 Projekt-azonosítók

A kvótákhoz **projekt-azonosító** kell. Konvenció:

| Típus | Azonosító tartomány | Példa |
|---|---|---|
| `/drive/<login>` | 100000 + uidNumber | `jkovacs` (uid 1001) → 101001 |
| `/projects` | 900 | fix |
| `/iroda/<csoport>` | 200000 + gidNumber | `penzugy` (gid 2005) → 202005 |

Az uidNumber és gidNumber lekérdezése:

```bash
ipa user-show jkovacs --raw | grep uidnumber
ipa group-show penzugy --raw | grep gidnumber
```

### 5.3 Projektnevek regisztrálása

Két fájlt kell szerkeszteni (egyszer, és amikor új projekt jön):

`/etc/projid` (név → azonosító):

```
drive-jkovacs:101001
projects:900
iroda-penzugy:202005
```

`/etc/projects` (azonosító → könyvtár):

```
101001:/srv/share/drive/jkovacs
900:/srv/share/projects
202005:/srv/share/iroda/penzugy
```

**Szabály:** ezeket a fájlokat **verziókövetésben** tartsd (lásd 15. fejezet).

---

## 6. Könyvtárak létrehozása

### 6.1 Alapmappák

```bash
sudo mkdir -p /srv/share/{drive,projects,iroda}
```

### 6.2 /projects – közös mappa

```bash
sudo chown root:dolgozok /srv/share/projects
sudo chmod 2770 /srv/share/projects
sudo setfacl -d -m g:dolgozok:rwx /srv/share/projects
sudo setfacl -m g:dolgozok:rwx /srv/share/projects
sudo xfs_quota -x -c 'project -s projects' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=500g projects' /srv/share
```

**Mit csinál:**
- `2770`: a csoport tagjai írhatnak, mások nem látnak semmit.
- `setfacl -d`: az új almappák is megkapják a csoport jogait.
- `project -s`: a mappa tartalma a 900-as projekthez tartozik.
- `limit -p bhard=500g`: kemény határ 500 GB.

### 6.3 /iroda/penzugy – csoportmappa

```bash
sudo mkdir -p /srv/share/iroda/penzugy
sudo chown root:penzugy /srv/share/iroda/penzugy
sudo chmod 2770 /srv/share/iroda/penzugy
sudo setfacl -d -m g:penzugy:rwx /srv/share/iroda/penzugy
sudo setfacl -m g:penzugy:rwx /srv/share/iroda/penzugy
sudo xfs_quota -x -c 'project -s iroda-penzugy' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=100g iroda-penzugy' /srv/share
```

**Példa új csoportmappára:** ugyanezeket a parancsokat futtasd le a csoport nevének és azonosítójának cseréjével, majd vedd fel az `/etc/projid` és `/etc/projects` fájlokba.

### 6.4 /drive – a felhasználók mappái

A `/drive/<login>` mappákat **kézzel is létre lehet hozni**, de nagy létszámnál az automatizálás kell (9. fejezet). Egy mappa kézi létrehozása:

```bash
sudo mkdir /srv/share/drive/jkovacs
sudo chown 1001:1001 /srv/share/drive/jkovacs     # uidNumber:gidNumber
sudo chmod 0700 /srv/share/drive/jkovacs
sudo xfs_quota -x -c 'project -s drive-jkovacs' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=15g drive-jkovacs' /srv/share
```

**Figyelem:** a `chown` **számmal** adj meg mindent (uidNumber:gidNumber). Így a mappa tulajdonosa akkor is jó lesz, ha a név-feloldás (SSSD) épp lassú.

---

## 7. NFS export Kerberos-szal

### 7.1 /etc/exports

```
/srv/share  *.example.com(rw,sec=krb5p,root_squash,fsid=0,no_subtree_check)
```

**Mit jelentenek a beállítások:**

| Beállítás | Jelentés |
|---|---|
| `rw` | Írhatnak is |
| `sec=krb5p` | Titkosított, Kerberos-hitelesített forgalom. Ez az ajánlott mód. |
| `root_squash` | A kliens root-ja nem lesz root a szerveren |
| `fsid=0` | Ez a gyökér NFSv4-ben. A kliensek így `fs01:/drive/…` alakban érik el. |

Alkalmazás:

```bash
sudo exportfs -ra
sudo exportfs -v
```

### 7.2 Idmap – a névfordítás miatt

NFSv4 a felhasználóneveket domain-alapon küldi. A szervernek és a klienseknek **ugyanazt a domaint** kell használnia:

`/etc/idmapd.conf` (a fájlszerveren és minden kliensen):

```
[General]
Domain = example.com
```

Majd:

```bash
sudo systemctl restart nfs-idmapd nfs-server
```

Ha egy fájl tulajdonosa `nobody` vagy `nfsnobody`, szinte biztos, hogy a domain nem egyezik.

### 7.3 Szolgáltatások indítása

```bash
sudo systemctl enable --now rpc-gssd    # kliensen kötelező; szerveren a gssproxy-n át elég
sudo systemctl enable --now nfs-server nfs-idmapd gssproxy
```

---

## 8. Kliens: automount a FreeIPA-ból

A kliens automount-térképeit **az IPA-ban** tartjuk, és az SSSD húzza le. Így minden gép ugyanazt látja.

### 8.1 Automount hely

Ha még nincs (v2 szerint már lehet):

1. **Network Services → Automount → Locations → Add**
2. **Location:** `default`

### 8.2 Indirect térképek

A `default` helyen:

1. **Maps → Add**: `auto.master` (ha már van, ne vegyél fel újat)
2. **Maps → Add**: `auto.drive`, `auto.iroda`

### 8.3 Kulcsok az auto.master-ben

Kattints az `auto.master` térképre, majd **Keys → Add** (három kulcs):

| Key | Mount information |
|---|---|
| `/drive` | `auto.drive` |
| `/iroda` | `auto.iroda` |
| `/projects` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/projects` |

### 8.4 A /drive térkép (a fő mintázat)

Kattints az `auto.drive` térképre, majd **Keys → Add**:

| Key | Mount information |
|---|---|
| `*` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/drive/&` |

**Mit jelent:** ha valaki a `/drive/jkovacs` mappába lép, az autofs a `*` kulcsra illeszkedik (`&` = `jkovacs`), és a `fs01:/drive/jkovacs` csatolódik. Mindenki csak a saját mappáját éri el, mert a szerveren a jogok így vannak.

### 8.5 Az /iroda térkép

Az `auto.iroda` térképen:

| Key | Mount information |
|---|---|
| `*` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/iroda/&` |

A `penzugy` csoport tagjai így a `/iroda/penzugy` mappát látják, mert a szerveren csak ők férnek hozzá.

### 8.6 Kliens-ellenőrzés

```bash
sudo sss_cache -E
ls /drive                 # üres lehet (autofs nem sorolja fel az összeset)
cd /drive/$USER && pwd
ls /projects
mount | grep -E 'drive|projects|iroda'
```

### 8.7 Kényelmi link: a saját mappa a home-ban

A felhasználó a `/drive/<login>` helyett kényelmesebben a home-jából érje el:

```bash
ln -s /drive/$USER ~/drive
```

Ez kézzel is megtehető, de még jobb, ha a `/etc/skel`-be egy belépési szkript kerül, vagy a kérés a belépési scriptben automatizált. A lényeg: a `~/drive` egy link, amely a távoli mappába mutat.

---

## 9. Felhasználók automatikus kiszolgálása (/drive)

Minden új munkatársnak automatikusan jöjjön létre a `/drive/<login>` mappa és a kvóta. Ezt egy kis script végzi, ami az IPA-ból olvassa a felhasználókat.

### 9.1 A script

Mentsd el: `/usr/local/sbin/drive-provision.sh`

```bash
#!/usr/bin/env bash
# drive-provision.sh – /drive mappák és 15 GB kvóta létrehozása az IPA-felhasználókhoz
# Futtatás: root, naponta cron-ból. Először tesztelj --dry-run kapcsolóval.
set -euo pipefail

BASE=/srv/share/drive
MOUNT=/srv/share
QUOTA=15g
DRY=${1:-}

ipa user-find --sizelimit=0 --raw \
  | awk -F': ' '/^  uid:/{u=$2} /^  uidnumber:/{print u, $2}' \
  | while read -r login uid; do
      dir="$BASE/$login"
      pid=$((100000 + uid))
      name="drive-$login"

      if [[ -d "$dir" ]]; then
        continue                          # már létezik
      fi

      echo "Új /drive mappa: $login (uid $uid, projekt $pid)"
      [[ "$DRY" == "--dry-run" ]] && continue

      mkdir -p "$dir"
      chown "$uid:$uid" "$dir"
      chmod 0700 "$dir"

      grep -q "^$name:" /etc/projid   || echo "$name:$pid" >> /etc/projid
      grep -q "^$pid:" /etc/projects  || echo "$pid:$dir"  >> /etc/projects

      xfs_quota -x -c "project -s $name" "$MOUNT"
      xfs_quota -x -c "limit -p bhard=$QUOTA $name" "$MOUNT"
    done
```

### 9.2 Használat

```bash
sudo /usr/local/sbin/drive-provision.sh --dry-run   # csak kiírja, mit csinálna
sudo /usr/local/sbin/drive-provision.sh             # éles futtatás
```

**Cron (naponta 02:00):**

```bash
echo '0 2 * * * root /usr/local/sbin/drive-provision.sh >> /var/log/drive-provision.log 2>&1' \
  | sudo tee /etc/cron.d/drive-provision
```

### 9.3 Mit csinál, amit érdemes tudni

- **Idempotens:** ha a mappa már létezik, kihagyja. Többször futtatható.
- **Nem töröl:** a kilépett felhasználók mappáját nem távolítja el. Azt kézzel, a 11.3 recept szerint kezeld.
- **Naplózza:** a `/var/log/drive-provision.log` fájlba írja, mi történt.

---

## 10. Közös mappák (/projects, /iroda)

### 10.1 Új csoportmappa – teljes példa

**Cél:** a `web-ops` csoport kapjon 100 GB-os mappát `/iroda/web-ops` néven.

1. **IPA-ban:** hozd létre a csoportot (POSIX!): **Identity → User Groups → Add** → `web-ops`
2. Adj tagokat: **Members → Add** → `jkovacs`, `pnagy`
3. **A fájlszerveren:**

```bash
sudo mkdir -p /srv/share/iroda/web-ops
GID=$(getent group web-ops | cut -d: -f3)
echo "iroda-web-ops:$((200000 + GID))" | sudo tee -a /etc/projid
echo "$((200000 + GID)):/srv/share/iroda/web-ops" | sudo tee -a /etc/projects
sudo chown root:web-ops /srv/share/iroda/web-ops
sudo chmod 2770 /srv/share/iroda/web-ops
sudo setfacl -d -m g:web-ops:rwx /srv/share/iroda/web-ops
sudo setfacl -m g:web-ops:rwx /srv/share/iroda/web-ops
sudo xfs_quota -x -c 'project -s iroda-web-ops' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=100g iroda-web-ops' /srv/share
```

4. **Ellenőrzés kliensen** (a `web-ops` tagjával):

```bash
ls /iroda/web-ops
touch /iroda/web-ops/teszt.txt && rm /iroda/web-ops/teszt.txt
```

### 10.2 Tag kiadása egy csoportból

Az IPA-ban: **Identity → User Groups → web-ops → Members** → jelöld ki a nevet → **Remove**.

**Eredmény:** a személy a következő belépéstől (vagy az SSSD-cache lejártától) nem éri el a mappát. Azonnal kérd: `sudo sss_cache -E` a kliensen.

**Figyelem:** a már meglévő fájlok tulajdonosa nem változik. Ha a személy fájlját a csoport továbbra is használja, az átadás külön feladat (lásd 11.4).

### 10.3 Fájlok törlésének megakadályozása (sticky bit)

Ha a `/projects`-ben ne lehessen mások fájljait törölni:

```bash
sudo chmod +t /srv/share/projects
```

Így a mappában mindenki írhat, de a törlés csak a fájl tulajdonosának lehet.

---

## 11. Napi receptek

### 11.1 Új munkatárs (webes csapat)

1. **IPA:** hozd létre a felhasználót (v2, 7.1)
2. **Member of:** adj hozzá csoportokat: `dolgozok`, `web-ops`
3. **Ellenőrzés:** a fájlszerveren a következő éjszakai script létrehozza a `/drive/<login>` mappát.
   Sürgős esetben kézzel: `sudo /usr/local/sbin/drive-provision.sh`
4. **Kliensen:** a felhasználó belép, és: `cd /drive/$USER && touch proba.txt`

### 11.2 Kvóta-túllépés (például: 15 GB betelt)

1. Ellenőrzés:

```bash
sudo xfs_quota -x -c 'report -p -h' /srv/share | grep drive-jkovacs
```

2. Döntés a tickethez:
   - Megállapodás szerint a kvóta emelhető: `sudo xfs_quota -x -c 'limit -p bhard=20g drive-jkovacs' /srv/share`
   - Ha nem, a felhasználóval közösen kell takarítani, vagy a nagy fájlokat a `/projects`-be áthelyezni.

3. A változtatást naplózd (15. fejezet).

### 11.3 Kilépő munkatárs

1. **IPA:** tiltsd le a fiókot (v2, 7.6) — **azonnal**.
2. **Fájlok átadása:** egyeztess a vezetővel, ki kapja meg a munkát. Ezt a folyamatot lásd 11.4.
3. **Tulajdonjog átadása** a `/drive/<login>` tartalmáról, ha szükséges. Ez csak a szerveren, root-ként lehetséges:

```bash
sudo chown -R 1005:1005 /srv/share/drive/kovacs-janos   # az új tulajdonos uidNumber-je
```

4. **Kvóta és projekt eltávolítása** (a mappa megmarad archívumnak, de nem számít rá senki):

```bash
sudo xfs_quota -x -c 'limit -p bhard=0 drive-kovacs-janos' /srv/share
```

5. **Archiválás:** a mappát mentsd (13. fejezet), majd döntés alapján töröld vagy tartsd meg.

**Szabály:** a `/drive` tartalma nem törlődik automatikusan. Mindig ticket és jóváhagyás kell hozzá.

### 11.4 Csoportváltás vagy átadás

Ha valaki átvesz egy munkát, és a fájlok is hozzá kerülnek:

```bash
sudo chown -R 1010:2005 /srv/share/iroda/penzugy/regi-szerzodesek
```

A `2005` a `penzugy` csoport gidNumber-je, a `1010` az új felelős uidNumber-je.

### 11.5 Megosztás a csoportmappában: 'elfelejtett jog'

Ha valaki nem éri el a mappát:

1. IPA: **Member of** – benne van-e a csoportban?
2. Kliensen: `id jkovacs` – látszik-e a csoport?
3. `sudo sss_cache -E`, majd újra.
4. Ha még mindig nem: fájlszerveren `ls -ln /srv/share/iroda/penzugy` – a csoport jó-e?

---

## 12. Kvóta-figyelés és riasztás

### 12.1 Áttekintés

```bash
sudo xfs_quota -x -c 'report -p -h' /srv/share
```

**Példa kimenet:**

```
Project quota on /srv/share
Project ID   Used   Soft   Hard
drive-jkovacs    9.8G    0      15G
projects       412G    0     500G
iroda-penzugy   71G    0     100G
```

### 12.2 Riasztás 90%-nál

Egy egyszerű napi script (`/usr/local/sbin/quota-alert.sh`):

```bash
#!/usr/bin/env bash
set -euo pipefail
xfs_quota -x -c 'report -p -N' /srv/share \
  | awk '$3 > 0 && $2/$3 > 0.9 {print $1}' \
  | while read -r name; do
      echo "90% feletti kvóta: $name" | logger -t quota-alert
    done
```

A kimenetet cron után e-mailben vagy a monitoring-rendszerbe küldd. (A `$2`, `$3` mezők a verziótól függően eltérhetnek. Első futtatás előtt ellenőrizd a `report -p -N` kimenetét.)

---

## 13. Mentés és helyreállítás

A `/drive` és `/iroda` tartalma a cég munkája. **Ezt a mentést nem lehet kihagyni.**

### 13.1 Alapelvek

- **Napi inkrementális mentés** (változások).
- **Heti teljes mentés.**
- **Legalább egy példány más helyszínen.**
- **Rendszeres helyreállítási próba** (havonta egy fájl visszaállítása).

### 13.2 Példa: rsync alapú napi mentés

```bash
sudo rsync -aHAX --delete --numeric-ids /srv/share/ /mnt/backup/share/
```

**Figyelem:** a `--delete` törli a célból a már nem létező fájlokat. Ez hasznos, de csak akkor, ha a céloldalon van verziózás vagy snapshot.

### 13.3 Snapshot

Ha LVM-et használsz, a `/srv/share` snapshot-olható. Egy szabályos napi snapshot a visszaállítást gyorsítja, a teljes mentést nem helyettesíti.

### 13.4 Helyreállítás felhasználónak

1. Kérés ticketben: mi, mikor, melyik fájl.
2. A mentésből kimásolni egy másik mappába, nem az eredetibe.
3. A felhasználónak megmutatni, és jóváhagyatni.

---

## 14. Windows-kliensek (Samba)

**Ez a fejezet haladó.** Ha a cégben Windows-gépek is vannak, a `/drive` és `/iroda` az SMB-protokollon is elérhető kell legyen. Ezt a Samba csinálja.

### 14.1 Mit kell tudni előre

- A Samba és a FreeIPA integrálása külön tervezést igényel (tartomány-összekapcsolás, ID-leképezés).
- Kvóta és jogok ugyanazok maradnak: a Samba csak a fájlrendszer jogait közvetíti.
- Ha nincs tapasztalatod, kérj külső segítséget, vagy előbb csak Linux-kliensekkel dolgozz.

### 14.2 Alapelvek (nem teljes leírás)

- A Samba szolgáltatás principal: `cifs/fs01.example.com` (az IPA-ban: **Identity → Services → Add**, név: `cifs`).
- A megosztás a `/srv/share` gyökérről nyílik, a jogok a POSIX-jogok szerint érvényesülnek.
- Az `smb.conf` és az ID-leképezés beállítása a Samba és az IPA hivatalos dokumentációja szerint történjen.

---

## 15. Verziókövetés és dokumentálás

### 15.1 Mit kell verziózni

| Fájl | Miért |
|---|---|
| `/etc/exports` | Ki éri el a fájlszervert |
| `/etc/projid`, `/etc/projects` | A kvóta-azonosítók |
| `/etc/idmapd.conf` | A domain beállítás |
| `/usr/local/sbin/*.sh` | Az automatizáló scriptek |
| Automount-térképek | Exportálás az IPA-ból (lásd lent) |
| `CHANGELOG.md` | Ki mikor mit változtatott |

### 15.2 Export a git-be (heti)

```bash
#!/usr/bin/env bash
set -euo pipefail
REPO=/root/fs-config
mkdir -p "$REPO"
cp /etc/exports /etc/projid /etc/projects /etc/idmapd.conf "$REPO/"
cp /usr/local/sbin/drive-provision.sh /usr/local/sbin/quota-alert.sh "$REPO/"
ipa automountmap-find default --raw > "$REPO/automount-maps.txt"
cd "$REPO"
git add -A
git commit -m "snapshot $(date +%F) – TICKET-xxx" || echo "nincs változás"
```

### 15.3 Változtatási napló

`CHANGELOG.md`, példa:

```
## 2026-12-24 – jkovacs-adm
- Új csoportmappa: /iroda/web-ops, 100 GB (TICKET-202)
- Kvóta emelés: drive-pnagy 15G → 20G (TICKET-203)
```

---

## 16. Hibaelhárítás

| Tünet | Valószínű ok | Megoldás |
|---|---|---|
| `Permission denied` a mappában | Nincs csoporttagság, vagy nincs érvényes Kerberos-jegy | `klist` a kliensen; `id <login>`; `sudo sss_cache -E` |
| `access denied by server` csatoláskor | Rossz `sec=` mód, vagy nincs export | Az `exports` és az automount `sec=` mód egyezzen (`krb5p`) |
| Fájlok tulajdonosa `nobody` | Idmap domain nem egyezik | `/etc/idmapd.conf` `Domain` mindenhol `example.com`, majd `nfs-idmapd` újraindítás |
| Mappa nem jön létre új usernek | A `drive-provision.sh` még nem futott | Futtasd kézzel, és nézd meg a logot: `/var/log/drive-provision.log` |
| `Disk quota exceeded` / nem lehet írni | A kvóta betelt | `xfs_quota -x -c 'report -p -h'`, lásd 11.2 |
| Kvóta nem számol | A `prjquota` nincs az `fstab`-ban, vagy a projekt nincs a `/etc/projects`-ben | Ellenőrizd a 5.1 és 5.3 pontokat, újracsatolás |
| Automount nem csatolja le a mappát | Hiányzó kulcs az IPA-ban, vagy SSSD-cache | `ipa automountmap-show auto.drive`, `sudo sss_cache -E`, majd `systemctl restart autofs` |
| NFS-mount hang | Hálózat, DNS, vagy `rpc-gssd` nem fut | `systemctl status rpc-gssd`, DNS-ellenőrzés `dig fs01.example.com` |
| `/drive` tartalmát más is látja | A mappajog nincs 0700 | `ls -ld /srv/share/drive/*` és `chmod 0700` |

---

## 17. Ellenőrzőlisták

### 17.1 Első beállítás

- [ ] Fájlszerver regisztrálva az IPA-ban (4.1)
- [ ] `nfs/fs01` principal és keytab (4.3)
- [ ] XFS `prjquota` opcióval csatolva (5.1)
- [ ] `/etc/projid`, `/etc/projects` kitöltve (5.3)
- [ ] `/srv/share/{drive,projects,iroda}` létrehozva (6.1)
- [ ] `/etc/exports` és `exportfs -ra` (7.1)
- [ ] `idmapd.conf` domain egyezik (7.2)
- [ ] Automount-térképek az IPA-ban (8)
- [ ] Teszt: egy kliens `ls /projects`, `cd /drive/$USER`
- [ ] Mentés beállítva és legalább egyszer visszaállítva (13)

### 17.2 Napi

- [ ] Új felhasználók: `/drive` mappa létrejött-e (drive-provision log)
- [ ] Kilépők: fiók letiltva, átadás elindítva
- [ ] Kvóta-riasztások áttekintése
- [ ] Változtatások naplózása

### 17.3 Heti

- [ ] Konfiguráció export git-be (15.2)
- [ ] Kvóta-riport áttekintése (12.1)
- [ ] Mentés ellenőrzése: sikeres-e az előző éjszakai futás

### 17.4 Havi

- [ ] Helyreállítási próba (13.4)
- [ ] Csoportmappák tagjainak felülvizsgálata (10.2)
- [ ] `/projects` és `/iroda` tartalmának kiürítése, ha szükséges (ticket alapján)

### 17.5 Negyedéves

- [ ] Admin- és csoporttagságok ellenőrzése (v2, 13.3)
- [ ] Kvótaigények felmérése
- [ ] Mentési stratégia és tárolókapacitás felülvizsgálata

---

*Ez a dokumentum élő anyag. Változtatás esetén növeld a verziószámot, és írd be a dátumot a fejlécbe.*
