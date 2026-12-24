# FreeIPA – adminisztrátori kisokönyv (v2.0, grafikus felület)

> **Kinek szól:** a rendszergazdáknak, akik napi szinten kezelik a felhasználókat, a root-jogokat és a megosztásokat.
> **Hogyan használd:** a fejezetek sorrendben épülnek egymásra. Első alkalommal olvasd végig, utána a 12. fejezet (napi receptek) a kézikönyv.
> **Verzió:** 2.0 · **Dátum:** 2026-12-24 · **Előző verzió:** 1.0 (parancssoros, `freeipa-admin-kisokonyv.md`)
>
> A példákban `example.com` domain és `ipa01.example.com` szerver szerepel. Ezeket cseréld a sajátodra.
> A menük neve a FreeIPA verziójától függően kissé eltérhet. Ha valami nem egyezik, keress rá a mezők nevére.

---

## Tartalomjegyzék

1. [Mielőtt elkezdesz: alapfogalmak](#1-mielőtt-elkezdesz-alapfogalmak)
2. [Belépés a grafikus felületre](#2-belépés-a-grafikus-felületre)
3. [A felület tájékozódás](#3-a-felület-tájékozódás)
4. [Névadási szabályok](#4-névadási-szabályok)
5. [A beállítás sorrendje (lépésről lépésre)](#5-a-beállítás-sorrendje-lépésről-lépésre)
6. [Csoportok](#6-csoportok)
7. [Felhasználók](#7-felhasználók)
8. [Hostok és hostcsoportok](#8-hostok-és-hostcsoportok)
9. [Sudo: root-jogok kiosztása](#9-sudo-root-jogok-kiosztása)
10. [HBAC: ki léphet be hova](#10-hbac-ki-léphet-be-hova)
11. [Megosztások: automount és NFS](#11-megosztások-automount-és-nfs)
12. [Napi receptek](#12-napi-receptek)
13. [Jelszó- és fiókbiztonság](#13-jelszó--és-fiókbiztonság)
14. [Ellenőrzés és tesztelés](#14-ellenőrzés-és-tesztelés)
15. [Mentés, verziókövetés, naplózás](#15-mentés-verziókövetés-naplózás)
16. [Hibaelhárítás](#16-hibaelhárítás)
17. [Szószedet](#17-szószedet)
18. [Ellenőrzőlisták](#18-ellenőrzőlisták)

---

## 1. Mielőtt elkezdesz: alapfogalmak

A FreeIPA egy központi azonosító-szolgáltatás. Egy helyen tartja nyilván a felhasználókat, a csoportokat, a gépeket és a jogosultságokat, és ezeket az összes kliensgépre szétosztja. Ezért **egy hibás módosítás azonnal mindenhol érvényesül.** Gondolkodj el, mielőtt mentesz.

| Fogalom | Mit jelent | Példa |
|---|---|---|
| **User** (felhasználó) | Egy személy vagy szolgáltatásfiók, saját bejelentkezési névvel | `jkovacs` |
| **Group** (csoport) | Felhasználók gyűjteménye. Jogot **csoporton keresztül** érdemes adni | `web-ops` |
| **Host** (gép) | A FreeIPA-ban regisztrált szerver vagy munkaállomás | `web01.example.com` |
| **Host group** (gépcsoport) | Gépek gyűjteménye | `webservers` |
| **Sudo rule** (sudo-szabály) | Ki futtathat mit, melyik gépen, root-ként | "web-ops a webservers gépeken futtathat systemctl-t" |
| **Sudo command** / **command group** | Egy konkrét parancs / parancsok csoportja | `/usr/bin/dnf` |
| **HBAC rule** | Ki léphet be melyik gépre, milyen szolgáltatással (SSH, login) | "web-ops SSH-zhat a webservers gépekre" |
| **Automount map** | Távoli megosztás csatolása a kliensen, igény szerint | `/projects` → NFS |
| **Netgroup** | Gépek hálózati csoportja, főleg NFS-exporthoz | `nfs-clients` |

### 1.1 A három döntő szabály

1. **Jogot csoportnak adj, felhasználónak nem.** Ha valaki változik, csak a csoporttagságát kell módosítanod.
2. **Minimum jog.** Ne adj `ALL` (minden) parancsot, ha egy lista is elég.
3. **Minden változtatás ticketben van.** A ticket-szám bekerül a leírás mezőbe. Ez a későbbi visszakeresést segíti.

### 1.2 Példa a három szabály alkalmazására

Egy új webfejlesztő csatlakozik:
- **Rossz:** közvetlenül sudo-jogot adsz a `pnagy` felhasználónak.
- **Jó:** felveszed a `web-dev` csoportba, amelyhez a meglévő szabályok már tartoznak.

Ha elhagyja a céget, csak a csoportból veszed ki. Minden jog automatikusan megszűnik.

---

## 2. Belépés a grafikus felületre

1. Nyisd meg a böngészőben: `https://ipa01.example.com/ipa/ui`
2. Jelentkezz be **a saját admin fiókoddal**, például `jkovacs-adm`. A közös `admin` fiókot ne használd napi munkára.
3. Ha a böngésző már kapott Kerberos-jegyet (domain gépről vagy `kinit` után), a belépés SSO-val automatikus.

### 2.1 Admin fiók szabályai

- Minden admin külön fiókot kap, például `jkovacs-adm`.
- Az admin fiók nem használ e-mailt és nem jár internetre a mindennapi munkához.
- Ha egy admin távozik, az admin fiókját is le kell tiltani (lásd 7.7).

### 2.2 Kijelentkezés

Mindig a jobb felső sarokban lévő felhasználónévből, **Log out** menüponttal. Közös gépen ez különösen fontos.

---

## 3. A felület tájékozódás

A felső menüsor fő fülei:

| Fül | Mire való | Gyakran használt almenü |
|---|---|---|
| **Identity** | Felhasználók, csoportok, gépek | Users, User Groups, Hosts, Host Groups, Netgroups |
| **Policy** | Jogosultsági szabályok | Host-Based Access Control, Sudo (Rules, Commands, Command Groups), Automount |
| **Authentication** | Tanúsítványok, jelszó-, azonosítási beállítások | Certificates, Password Policies |
| **Network Services** | Automount és egyéb hálózati szolgáltatások | Automount |
| **IPA Server** | Szerver-szintű beállítások | Configuration, Topology |

### 3.1 Általános munkamenet egy objektumon

Minden listában ugyanígy dolgozol:

1. Kattints a kívánt objektumra (például egy csoportnévre). Megnyílik a részletes nézet.
2. A jobb felső részen találod a **Actions** (műveletek) menüt: Delete, Disable, Enable stb.
3. A mezők szerkesztéséhez kattints a ceruzás ikonra, vagy a mező melletti **Edit**-re.
4. Mentéshez **Save** (vagy a jobb alsó sarokban **Update**). Ha nem mented, a változás elvész.
5. Új objektumnál a lista felett lévő **Add** gombbal nyitod a varázslót.

### 3.2 Keresés és szűrés

- A lista tetején lévő **keresőmezőbe** írj be egy nevet vagy részletet (például `kovacs`).
- Az oszlopfejlécre kattintva rendezed a listát.
- A keresés alapértelmezetten csak a név és a rövid leírás mezőben keres.

---

## 4. Névadási szabályok

Nagyobb környezetben a névadás döntő. Későbbi keresésnél és auditnál ezen múlik a gyors eligazodás.

| Objektum | Séma | Példa |
|---|---|---|
| Felhasználó | `keresztnév.vezetéknév` vagy `vezetéknév` (cégen belül egységes) | `janos.kovacs` vagy `jkovacs` |
| Admin fiók | `<login>-adm` | `jkovacs-adm` |
| Szolgáltatásfiók | `svc-<szolgáltatás>` | `svc-backup` |
| Szerepkör-csoport | `<szerep>` rövid kisbetűvel | `web-ops`, `db-admins` |
| Sudo-szabály | `sudo-<célcsoport>-<mit>` | `sudo-web-ops-service` |
| Sudo-parancscsoport | `cmd-<tartalom>` | `cmd-pkg-tools` |
| HBAC-szabály | `hbac-<célcsoport>-<szolgáltatás>` | `hbac-web-ops-ssh` |
| Hostcsoport | `hg-<szerep>` | `hg-webservers`, `hg-db` |
| Netgroup | `ng-<cél>` | `ng-nfs-clients` |

### 4.1 Miért jó ez?

Ha az auditban a `sudo-full-admin-*` nevű szabályokat keresed, egy keresésre megvan az összes. Ha egy csoport neve `csoport1`, a 3 hónap múlva senki nem fogja tudni, mire való.

---

## 5. A beállítás sorrendje (lépésről lépésre)

Ha új környezetet állítasz be, ezt a sorrendet tartsd. A függőségek miatt fordított sorrend hibát okoz (például sudo-szabály nem jön létre gép nélkül).

| Lépés | Mit csinálsz | Fejezet |
|---|---|---|
| 1 | Csoportok létrehozása (szerep szerint) | 6 |
| 2 | Felhasználók létrehozása és csoportba sorolása | 7 |
| 3 | Gépek ellenőrzése, gépcsoportok létrehozása | 8 |
| 4 | Sudo-parancscsoportok létrehozása | 9.1 |
| 5 | Sudo-szabályok létrehozása | 9.2–9.5 |
| 6 | HBAC: az alapértelmezett `allow_all` kikapcsolása, majd saját szabályok | 10 |
| 7 | Megosztások (automount, netgroup) | 11 |
| 8 | Jelszópolitika és fiókbiztonság | 13 |
| 9 | Tesztelés (HBAC-teszt, kliensen `sudo -l`) | 14 |
| 10 | Mentés és dokumentáció | 15 |

**Fontos:** a 6. lépést (HBAC `allow_all` kikapcsolása) csak a 9. lépés után, a tesztelés előtt tedd meg. Különben kizárhatod magad a gépekről.

---

## 6. Csoportok

### 6.1 Csoport típusai

| Típus | Mire jó | Mikor használd |
|---|---|---|
| **POSIX** (alapértelmezett) | Van GID-je, fájl-jogosultságokhoz is használható | Megosztás, fájlhozzáférés |
| **Non-POSIX** | Nincs GID-je, csak szervezési vagy szabálycélra | Sudo-, HBAC-szabályokhoz |

**Szabály:** ha csak sudo vagy HBAC szabályhoz kell, **non-POSIX** csoport elég. Kevesebb a rendszerre gyakorolt hatás.

### 6.2 Új csoport létrehozása – példa

**Cél:** a webes üzemeltetők csoportja.

1. **Identity → User Groups → Add**
2. Mezők:
   - **Group name:** `web-ops`
   - **Description:** `Webszerverek üzemeltetése – TICKET-101`
   - **Non-POSIX group:** jelöld be, ha nem kell GID (sudo/HBAC célra)
3. **Add** (vagy **Add and Edit**, ha azonnal a tagokat is megadnád)

### 6.3 Tagok hozzáadása

1. **Identity → User Groups → web-ops**
2. Az **Members** fülön **Add**
3. Válassz a listából: `jkovacs`, `pnagy`
4. **Add**

### 6.4 Csoport beágyazása (nested group)

Akkor hasznos, ha egy csoport jogai az egész másik csoportra igazak.

**Példa:** a `web-ops` tagjai megkapják a `devops` jogait is.

1. **Identity → User Groups → devops**
2. **Members → Add → Groups**
3. Válaszd ki: `web-ops`

**Figyelem:** körkörös beágyazást (A tagja B-nek, B tagja A-nak) a rendszer nem enged, de átgondolatlan láncolásnál nehéz követni a jogokat. Maximum 2-3 szintet használj.

### 6.5 Csoport törlése

Előbb ellenőrizd, hol használják:

1. Nyisd meg a csoportot.
2. Nézd meg az **Sudo rules**, **HBAC rules** és **Member of** részeket.
3. Ha van hivatkozás, előbb vedd ki a szabályokból.
4. **Actions → Delete**

Törlés után a csoportra épülő szabályok is elvesztik ezt a tagot.

---

## 7. Felhasználók

### 7.1 Új felhasználó létrehozása – teljes példa

**Cél:** Kovács János, a webes csapat új tagja. A login: `jkovacs`.

1. **Identity → Users → Add**
2. Mezők:
   - **User login:** `jkovacs`
   - **First name:** `János`
   - **Last name:** `Kovács`
   - **Email:** `janos.kovacs@example.com`
   - **Login shell:** `/bin/bash`
   - **Password:** hagyd üresen, és jelöld be a **Random password** lehetőséget, ha van
3. **Add and Edit** (így azonnal megnyílik a részletes nézet a csoportokhoz)
4. A **Member of** részben add hozzá: `web-ops`
5. **Save**

**Az eredmény:** János első belépéskor jelszót kell cseréljen. A csoporttagság miatt megkapja a `web-ops` sudo- és HBAC-jogait.

### 7.2 Jelszó továbbítása

- A véletlen jelszót **ne e-mailben** küldd.
- Használj biztonságos csatornát (személyes átadás, titkosított üzenet).
- Ha a felhasználó nem tudja megváltoztatni a jelszavát, ellenőrizd az **Account status** mezőt.

### 7.3 Jelszó visszaállítása (elfelejtett jelszó)

1. **Identity → Users → jkovacs**
2. **Actions → Reset password** (vagy **Reset password** gomb a jobb felső részen)
3. A rendszer új véletlen jelszót generál, és az első belépéskor kötelező a csere.

### 7.4 Felhasználó adatainak módosítása

Példa: telefonszám frissítése.

1. **Identity → Users → jkovacs**
2. Kattints a mezőre, írd be: `+36 30 123 4567`
3. **Save**

### 7.5 Zárolt fiók feloldása

Ha valaki többször rosszul adta meg a jelszót, a fiók ideiglenesen zárolódik.

1. **Identity → Users → jkovacs**
2. Az **Account status** mezőben látszik: `Locked`
3. **Actions → Unlock**

### 7.6 Ideiglenes letiltás (szabadság, gyanús aktivitás)

1. **Identity → Users → jkovacs**
2. **Actions → Disable**
3. A státusz **Disabled** lesz. A csoporttagság és a jogok megmaradnak.
4. Visszaállítás: **Actions → Enable**

**Használd ezt**, ha a személy átmenetileg nem dolgozik, vagy egy gyanús eset vizsgálata miatt szünetet kell tartani.

### 7.7 Végleges kilépés (kilépő munkatárs)

Sorrend, amit mindig tarts:

1. **Letiltás** (7.6 szerint), még aznap.
2. **Csoporttagságok felmérése:** a részletes nézetben a **Member of** részben lásd az összes csoportot. Jegyezd fel őket a ticketbe.
3. **Hozzáférés-ellenőrzés:** nézd meg, van-e közvetlen sudo- vagy HBAC-szabály, amely nevén szerepel. Ha igen, vedd ki.
4. **Kulcsok és tanúsítványok visszavonása**, ha volt (Authentication → Certificates).
5. **Megtartott törlés:** **Actions → Delete** helyett a **Preserve** változatot használd (ha a verziód támogatja), vagy 30 nap után törlöd véglegesen.

**Miért fontos a várakozás?** Ha valaki hibásan lett kilépőnek jelölve, így visszaállítható. Ha az adat végleges törlődik, az visszafordíthatatlan.

### 7.8 Ideiglenes hozzáférés lejárati dátummal

Példa: egy külsős csak 2027. március 31-ig dolgozik.

1. **Identity → Users → kulso-anna**
2. **Account expiration** (vagy **Account expires**) mező: `2027-03-31`
3. **Save**

A fiók a dátum után automatikusan nem tud belépni.

---

## 8. Hostok és hostcsoportok

### 8.1 Gép regisztrálása

A gépet nem a grafikus felületen adod hozzá, hanem a gépen futtatott `ipa-client-install` paranccsal. Ezt a rendszergazda végzi a szerver telepítésekor vagy új gép felvételekor.

Ellenőrzés a felületen:

1. **Identity → Hosts**
2. Keresd meg a gépet, például `web01.example.com`
3. Ha itt látszik, a gép regisztrált és az IPA tudja kezelni.

### 8.2 Hostcsoport létrehozása – példa

**Cél:** a webszerverek egy csoportban legyenek.

1. **Identity → Host Groups → Add**
2. Mezők:
   - **Host group name:** `hg-webservers`
   - **Description:** `Webszerverek – production`
3. **Add and Edit**
4. A **Members → Hosts** részben add hozzá: `web01.example.com`, `web02.example.com`
5. **Save**

### 8.3 Javasolt gépcsoportok

| Csoport | Tartalom | Megjegyzés |
|---|---|---|
| `hg-webservers` | Webszerverek | Webops jogok |
| `hg-db` | Adatbázisszerverek | Csak DBA-k |
| `hg-workstations` | Munkaállomások | Általános felhasználóknak |
| `hg-admin-workstations` | Admin laptopok, jump host | Teljes sudo csak itt |
| `hg-backup` | Mentőszerverek | Szűk kör |

Tipp: a `hg-admin-workstations` csoportot a teljes sudo jogok szűkítésére használd (lásd 9.5).

---

## 9. Sudo: root-jogok kiosztása

A sudo azt szabályozza, hogy **ki futtathat mit, root-ként**. Ez a leggyakoribb napi feladat és a leginkább kockázatos. Ezért itt a legrészletesebb a leírás.

### 9.1 Parancsok és parancscsoportok

Mielőtt szabályt írsz, meg kell határoznod, mely parancsokat engeded.

#### Parancs felvétele

1. **Policy → Sudo → Sudo Commands → Add**
2. Mezők:
   - **Sudo command:** `/usr/bin/systemctl`
   - **Description:** `Szolgáltatáskezelés`
3. **Add**

**Példák szükséges parancsokra:**

| Parancs | Mire jó |
|---|---|
| `/usr/bin/systemctl` | Szolgáltatások indítása, leállítása |
| `/usr/bin/journalctl` | Naplók olvasása |
| `/usr/bin/dnf` | Csomagkezelés (Fedora / RHEL / Rocky) |
| `/usr/bin/yum` | Csomagkezelés (régebbi RHEL) |
| `/usr/bin/apt-get` | Csomagkezelés (Debian / Ubuntu) |
| `/usr/bin/rpm` | Csomagok lekérdezése |

Fontos: a teljes elérési utat írd be, ahogy a gépen van. Ellenőrizd: `which dnf` a kliensen.

#### Parancscsoport létrehozása

Ahelyett, hogy minden szabályban egyenként sorolnád a parancsokat, csoportba rendezed őket.

1. **Policy → Sudo → Sudo Command Groups → Add**
2. Mezők:
   - **Group name:** `cmd-pkg-tools`
   - **Description:** `Csomagkezelés és frissítés`
3. **Add and Edit**
4. A **Members** részben add hozzá: `/usr/bin/dnf`, `/usr/bin/yum`, `/usr/bin/rpm`
5. **Save**

Hasonlóan készíts egy `cmd-service-tools` csoportot a `systemctl` és `journalctl` parancsokkal.

### 9.2 Sudo-szabály: szolgáltatáskezelés webeseknek

**Cél:** a `web-ops` csoport a webszervereken újraindíthatja és nézheti a szolgáltatásokat, jelszó megadásával.

1. **Policy → Sudo → Sudo Rules → Add**
2. Mezők:
   - **Rule name:** `sudo-web-ops-service`
   - **Description:** `Webops: szolgáltatáskezelés – TICKET-102`
3. **Add and Edit**
4. Beállítások:
   - **Who (Users/Groups):** Add → Groups → `web-ops`
   - **Access this host (Hosts):** Add → Host Groups → `hg-webservers`
   - **Commands:** Add → Sudo Command Groups → `cmd-service-tools`
   - **Run as user:** `root` (alapértelmezett)
   - **Options:** hagyd üresen, a jelszó kérés marad
5. **Save**

**Az eredmény:** a `web-ops` tagjai a `hg-webservers` gépeken futtathatják a `systemctl` és `journalctl` parancsot root-ként, saját jelszavukkal.

### 9.3 Sudo-szabály: csomagkezelés és kliensfrissítés

Ez a szabály teszi lehetővé, hogy az admin a gépen **frissítést és programtelepítést** végezzen, root-ként.

**Cél:** az `it-admins` csoport a munkaállomásokon telepíthet és frissíthet csomagokat.

1. **Policy → Sudo → Sudo Rules → Add**
2. Mezők:
   - **Rule name:** `sudo-it-admins-pkg-update`
   - **Description:** `Kliens frissítés és programtelepítés – TICKET-103`
3. **Add and Edit**
4. Beállítások:
   - **Who:** Groups → `it-admins`
   - **Access this host:** Host Groups → `hg-workstations`
   - **Commands:** Sudo Command Groups → `cmd-pkg-tools`
   - **Run as user:** `root`
5. **Save**

**Példa használat a gépen:**

```bash
sudo dnf update          # rendszerfrissítés
sudo dnf install vlc     # program telepítése
sudo dnf remove vlc      # program eltávolítása
```

**Figyelem:** a `dnf` telepítés mindig a `root` jogát igényli. Ha ez a szabály nincs meg, a rendszer ezt írja: `user is not allowed to run sudo on host`.

### 9.4 Sudo-szabály: jelszó nélküli parancsok (NOPASSWD) – csak indokolt esetben

Egyes automatizált feladatok (például mentés, monitor-szkript) nem tudnak jelszót megadni. Ezeknél a jelszó kérés kikapcsolható, de **csak szűk parancskörre**.

**Példa:** a `svc-backup` szolgáltatásfiók futtathatja a mentőszkriptet jelszó nélkül.

1. **Policy → Sudo → Sudo Rules → Add**
2. Mezők:
   - **Rule name:** `sudo-svc-backup-nopasswd`
   - **Who:** Users → `svc-backup`
   - **Access this host:** Host Groups → `hg-backup`
   - **Commands:** Sudo Commands → `/usr/local/bin/backup.sh`
3. **Options** részben: **Add option** → `!authenticate`
4. **Save**

**Szabály:** a `!authenticate` opciót **soha** ne adj felhasználónak és teljes parancskörre. Csak olyan szolgáltatásfiókra, egy konkrét szkriptre.

### 9.5 Teljes admin sudo jog (teljes root)

Ez a legnagyobb hatású szabály. Csak a legszűkebb körnek, és csak a megbízható munkaállomásokon.

**Cél:** az `admins` csoport a `hg-admin-workstations` gépeken bármit futtathat root-ként.

1. **Policy → Sudo → Sudo Rules → Add**
2. Mezők:
   - **Rule name:** `sudo-full-admin-jump`
   - **Description:** `Teljes root – csak admin jump host – TICKET-104 – felülvizsgálat: 2027-06`
3. **Add and Edit**
4. Beállítások:
   - **Who:** Groups → `admins`
   - **Access this host:** Host Groups → `hg-admin-workstations`
   - **Commands:** a **Commands** mezőben válaszd: **Any command** (az `ALL` opció)
   - **Run as user:** `root`
5. **Save**

**Ellenőrzés:**
- Ha a szabály nem él, nézd meg, hogy az `admins` csoportnak tényleg van-e tagja, és a gép benne van-e a `hg-admin-workstations` csoportban.

**Szabály:** ne használj `!authenticate` opciót ezen a szabályon. A jelszó megadása az admin munkaállomáson is a biztonságot szolgálja.

### 9.6 Szabály engedélyezése, letiltása

Ha egy szabályt ideiglenesen ki akarsz kapcsolni (például incidens alatt):

1. **Policy → Sudo → Sudo Rules → sudo-web-ops-service**
2. **Actions → Disable**
3. Visszakapcsolás: **Actions → Enable**

### 9.7 Szabály tesztelése a gépen

Bejelentkezel a kliensre (például SSH-val, admin fiókkal), majd:

```bash
sudo -l -U jkovacs
```

**Példa kimenet:**

```
User jkovacs may run the following commands on web01:
    (root) /usr/bin/systemctl
    (root) /usr/bin/journalctl
```

Ha nem látszik az új jog, a kliens gyorsítótárát ürítsd:

```bash
sudo sss_cache -E
```

---

## 10. HBAC: ki léphet be hova

A sudo azt mondja meg, **mit futtathat**. A HBAC azt, hogy **ki léphet be egyáltalán** a gépre, és milyen szolgáltatáson (SSH, konzol, graphical login).

### 10.1 Az alapértelmezett `allow_all` szabály

A FreeIPA alapból tartalmaz egy `allow_all` szabályt, amely **mindenkinek mindenhova engedi a belépést.** Éles környezetben ezt ki kell kapcsolni, különben a HBAC-védelem nem működik.

**Első lépés (csak a tesztelés után, lásd 5. fejezet):**

1. **Policy → Host-Based Access Control → HBAC Rules**
2. Keresd meg: `allow_all`
3. **Actions → Disable**

### 10.2 Új HBAC-szabály – példa

**Cél:** a `web-ops` csoport SSH-zhat a webszervereken.

1. **Policy → Host-Based Access Control → HBAC Rules → Add**
2. Mezők:
   - **Rule name:** `hbac-web-ops-ssh`
   - **Description:** `Webops SSH webszervereken – TICKET-105`
3. **Add and Edit**
4. Beállítások:
   - **Who:** Groups → `web-ops`
   - **Accessing:** Host Groups → `hg-webservers`
   - **Via service:** Services → `sshd`
5. **Save**

**Gyakori szolgáltatások:**

| Szolgáltatás | Mire jó |
|---|---|
| `sshd` | SSH-bejelentkezés |
| `login` | Helyi konzol |
| `sudo` | Sudo-hozzáférés (ha külön kell kontrollálni) |
| `gdm-password` | Grafikus bejelentkezés (munkaállomás) |

### 10.3 HBAC-szabály letiltása vagy törlése

- Letiltás: **Actions → Disable** (visszakapcsolható).
- Törlés: **Actions → Delete** (visszafordíthatatlan, ritkán szükséges).

---

## 11. Megosztások: automount és NFS

A FreeIPA **nem exportálja** a fájlokat. Az export a fájlszerveren történik. Az IPA azt kezeli, hogy a kliensek **hogyan csatolják** a megosztást, és ki éri el.

### 11.1 Automount-helyek és térképek (csak egyszer kell)

**Cél:** a `/projects` mappa automatikusan csatolódjon az NFS-ről.

1. **Network Services → Automount → Locations → Add**
   - **Location:** `default`
2. Kattints a `default` helyre, majd **Maps → Add**
   - **Map name:** `auto.home`
3. Kattints a `auto.home` térképre, majd **Keys → Add**
   - **Key:** `projects`
   - **Mount information:** `-rw,hard,intr,sec=krb5 nfs01.example.com:/export/projects`
4. **Save**

**Eredmény:** a kliensen a `/projects` automatikusan csatolódik, ha valaki belép a mappába.

**Ellenőrzés kliensen:**

```bash
ls /projects
mount | grep projects
```

### 11.2 Netgroup: NFS-kliensek csoportja

**Cél:** a webszerverek elérhessék az NFS-megosztást.

1. **Identity → Netgroups → Add**
   - **Netgroup name:** `ng-nfs-clients`
2. **Members → Host Groups → Add** → `hg-webservers`
3. **Save**

A fájlszerver exportjában így hivatkozhatsz rá: `@ng-nfs-clients`.

### 11.3 Fájl-jogosultság: csoportok használata

A fájlszintű jogok a POSIX-csoportokon alapulnak. A fájlszerveren, a gépen futtatva:

```bash
sudo chgrp -R devops /export/projects
sudo chmod -R 2770 /export/projects
```

**Mit jelent a `2770`?**
- `2` = az új fájlok automatikusan a `devops` csoportba kerülnek
- `770` = tulajdonos és csoport teljes jogot kap, mások semmit

**Szabály:** a fájlok csoportját a fájlszerveren kell beállítani, a FreeIPA-ban csak a csoporttagságot kezeled.

### 11.4 Megosztás elérhetetlen, pedig a jog meg van adva

Lépések sorrendben:

1. Ellenőrizd, a felhasználó tagja-e a csoportnak: **Identity → Users → jkovacs → Member of**
2. A kliensen: `id jkovacs` – látszik-e a csoport?
3. Ha nem, ürítsd a cache-t: `sudo sss_cache -E`
4. Ellenőrizd a fájl jogait: `ls -ln /export/projects`

---

## 12. Napi receptek

Ezek a leggyakoribb feladatok lépésről lépésre. Ha bizonytalan vagy, ezt nyisd meg először.

### 12.1 Új munkatárs, webes csapat

1. **Users → Add**: `jkovacs`, a részletek megadása (7.1)
2. **Member of → web-ops**
3. **Save**
4. Ellenőrzés: a felhasználó kapjon jelszót, és az első belépéskor váltson jelszót.
5. Ticket lezárása, a csoporttagság dokumentálása.

### 12.2 Új munkatárs, IT admin

1. **Users → Add**: `jkovacs`
2. **Member of → it-admins**
3. **Save**
4. Admin fiókot is kapjon: **Users → Add**: `jkovacs-adm`, **Member of → admins**
5. Ellenőrzés: a `jkovacs-adm` fiókkal a munkaállomáson `sudo -l` kiírja a jogait.

### 12.3 Kilépő munkatárs

Lásd 7.7. Röviden:
1. **Disable** a fiókon
2. **Member of** feljegyzése a ticketbe
3. Közvetlen szabályok ellenőrzése
4. Kulcsok, tanúsítványok visszavonása
5. Törlés 30 nap után (vagy Preserve)

### 12.4 Admin programtelepítés egy munkaállomáson

Ha a `sudo-it-admins-pkg-update` szabályt kapott az admin:

```bash
sudo dnf install vlc
sudo dnf update
```

Ha nincs joga, az IPA-ban ellenőrizd:
1. **Policy → Sudo → Sudo Rules → sudo-it-admins-pkg-update**
2. Nézd meg: az admin tagja-e az `it-admins` csoportnak, és a gép a `hg-workstations`-ben van-e.

### 12.5 Új webszerver a rendszerbe

1. A gép regisztrált-e: **Identity → Hosts** (8.1)
2. Hozzáadás a hostcsoporthoz: **Host Groups → hg-webservers → Members → Hosts → Add**
3. Ellenőrzés a szerveren: `sudo -l -U jkovacs` (9.7)
4. Ha szükséges, a HBAC-tesztet elvégezni (14.1)

### 12.6 Ideiglenes jogosultság (például hibaelhárítás)

1. Hozz létre egy szabályt, név: `sudo-tmp-incident-2027-01-10`
2. A leírásba írd be a dátumot és a ticketet.
3. A szabályt a **Commands** mezőben korlátozd a szükséges parancsra.
4. A hibaelhárítás után **Disable** vagy **Delete**.

**Szabály:** ideiglenes szabály soha nem marad állandó. A ticket lezárásakor ellenőrizd, hogy törölted-e.

---

## 13. Jelszó- és fiókbiztonság

### 13.1 Jelszópolitika

**Policy → Password Policies** (vagy **Authentication → Password Policies**)

Javasolt alapbeállítás:

| Beállítás | Ajánlott érték | Miért |
|---|---|---|
| **Minimum length** | 12 | Alapvető biztonság |
| **Maximum lifetime (days)** | 90 | Rendszeres csere |
| **Password history** | 5 | Ne lehessen régi jelszót újra használni |
| **Maximum failures** | 5 | Brute-force védelem |
| **Lockout time (seconds)** | 600 | 10 perc zárolás |

**Admin csoportra szigorúbb szabály:**

1. **Password Policies → Add**
2. **Group:** `admins`
3. **Minimum length:** 16
4. **Maximum lifetime:** 60
5. **Priority:** 1 (kisebb szám = nagyobb prioritás)

### 13.2 Fiókállapot-ellenőrzés

Rendszeres ellenőrzés (heti):

1. **Identity → Users**
2. A szűrőben: **Account status** → `Locked` vagy `Disabled`
3. Nézd át, van-e olyan, akit már nem kellene látni (kilépettek).

### 13.3 Adminok listájának ellenőrzése

Negyedévente:

1. **Identity → User Groups → admins → Members**
2. Ellenőrizd, minden név aktív munkatárs-e.
3. A `sudo-full-admin-jump` szabály **Who** mezőjét is nézd át.

---

## 14. Ellenőrzés és tesztelés

### 14.1 HBAC-teszt a felületen

Mielőtt élesben kipróbálnád, ellenőrizd:

1. **Policy → Host-Based Access Control → HBAC Test**
2. Mezők:
   - **User:** `jkovacs`
   - **Host:** `web01.example.com`
   - **Service:** `sshd`
3. **Run test**
4. Eredmény: **Access granted** vagy **Access denied**

Ha tiltva van, a szabály felsorolja, melyik HBAC-szabály nem talált egyezést.

### 14.2 Sudo-teszt kliensen

```bash
sudo -l -U jkovacs
```

### 14.3 Csoporttagság ellenőrzése kliensen

```bash
id jkovacs
```

### 14.4 Új szabály utáni ellenőrzési sorrend

1. Mentés után várj 1–2 percet (replikáció).
2. Kliensen: `sudo sss_cache -E`
3. `sudo -l -U <login>`
4. Ha van HBAC-változás: `HBAC Test` a felületen.
5. Éles próbálkozás egy tesztfelhasználóval, ha van.

---

## 15. Mentés, verziókövetés, naplózás

A grafikus felület nem tárol verziókat. Ezért két dolgot érdemes csinálni:

### 15.1 Változtatási napló (kötelező)

Egy közös táblázatban vagy `CHANGELOG.md`-ben vezesd a változásokat:

| Dátum | Ki | Mit | Ticket |
|---|---|---|---|
| 2026-12-24 | jkovacs-adm | Új csoport: `web-ops` | TICKET-101 |
| 2026-12-24 | jkovacs-adm | Sudo-szabály: `sudo-web-ops-service` | TICKET-102 |

**Szabály:** minden módosítás bekerül a naplóba, még akkor is, ha kicsi.

### 15.2 Rendszeres export (ajánlott)

A grafikus felületen nincs exportgomb minden objektumra, ezért a parancssor használható **csak mentési célra** (egy admin futtatja, heti rendszerességgel):

```bash
ipa sudorule-find --all --raw > sudorules-$(date +%F).txt
ipa group-find --all --raw > groups-$(date +%F).txt
ipa hbacrule-find --all --raw > hbacrules-$(date +%F).txt
```

A kimenetet tárold verziókövetett helyen (git-repó), és a commit üzenetbe írd a ticket-számot. Így a `git diff` megmutatja, mi változott.

### 15.3 Naplók megnézése

- **IPA Server → Configuration**: általános beállítások
- A szerveren: `journalctl -u ipa` (a gép naplója)
- Kliensen: `journalctl -u sssd` (ha a gyorsítótár vagy a bejelentkezés hibás)

---

## 16. Hibaelhárítás

| Tünet | Valószínű ok | Megoldás |
|---|---|---|
| A felület `Login failed` hibát ad | Rossz jelszó vagy zárolt fiók | Jelszó ellenőrzése, **7.5** |
| Új sudo-jog nem él a gépen | SSSD gyorsítótár | `sudo sss_cache -E`, majd `sudo -l -U <login>` |
| `user is not allowed to run sudo on host` | Hiányzik a sudo-szabály, vagy nem a megfelelő gépen | **9.2–9.7** |
| HBAC-teszt szerint tiltva | Nincs HBAC-szabály, vagy `allow_all` már ki van kapcsolva | **10**, HBAC Test |
| Kliens nem látja a csoportot | Replikáció vagy SSSD késés | Várj 2 percet, `sudo sss_cache -E` |
| Megosztás nem érhető el, pedig a csoport jó | Fájl-jogosultság vagy automount | **11.4** |
| `Ticket expired` a parancssorban | Lejárt Kerberos-jegy | `kinit <admin-login>` |
| Felhasználó nem tud jelszót cserélni | Lejárt, vagy a jelszópolitika nem engedi | Ellenőrizd **13.1** |

---

## 17. Szószedet

| Kifejezés | Jelentés |
|---|---|
| **Realm** | A FreeIPA-domain, például `EXAMPLE.COM` (nagybetűvel) |
| **Kerberos** | A belépést intéző hitelesítési rendszer, jegyekkel |
| **Ticket** | Egy érvényes belépési igazolás, általában 24 óra |
| **SSSD** | A kliensen futó szolgáltatás, amely a FreeIPA adatait helyben gyorsítótárazza |
| **HBAC** | Host-Based Access Control, ki léphet be hova |
| **Sudo** | Parancs futtatása más felhasználóként, általában root-ként |
| **Replikáció** | Változtatások szétosztása a FreeIPA szerverek között |
| **Netgroup** | Gépek hálózati csoportja |
| **POSIX** | Unix-jellegű csoport, GID-del |
| **Preserve** | Törlés, amelyből még visszaállítható a fiók |

---

## 18. Ellenőrzőlisták

### 18.1 Napi

- [ ] Kérések feldolgozása ticketben
- [ ] Új felhasználók: létrehozás, csoport, jelszó továbbítása
- [ ] Kilépők: letiltás, jogvisszavonás
- [ ] Változtatások bejegyzése a napló
- [ ] Zárolt fiókok ellenőrzése

### 18.2 Heti

- [ ] `ipa-healthcheck` futtatása az IPA-szerveren
- [ ] Fiókállapot-ellenőrzés (13.2)
- [ ] Parancssori export mentésre (15.2)
- [ ] Ideiglenes szabályok törlése, ha a ticket lezárult

### 18.3 Negyedéves

- [ ] Adminok listájának felülvizsgálata (13.3)
- [ ] Sudo- és HBAC-szabályok átnézése
- [ ] `sudo-full-admin-*` szabályok szükségességének felülvizsgálata
- [ ] Jelszópolitika ellenőrzése

---

*Ez a dokumentum élő anyag. Változtatás esetén növeld a verziószámot, és írd be a dátumot a fejlécbe.*
