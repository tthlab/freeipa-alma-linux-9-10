# FreeIPA + fájlszerver – gyakorlati tananyag nulláról (v4.7)

> **Változásnapló v4.7 (2026-12-24)**
> - **F17.4 (`backupcopy` előkészítése):** konkrét, korlátozott `backupcopy` fiók, `/mnt/backup/ipa` jogosultságok és kulcsos átadás dokumentálva.
> - **F17.5 (hibakeresési mátrix):** tömör áttekintés a `restic copy`, lock (`unlock`), `check` és `restore` hibák kezelésére.
> - **F0.2 & F18.3 (boríték-őrző redundancia):** tartalék boríték-őrző / kétkulcsos széf-szabály Varga Eszter távollétére.
> - **S2 & S6 (WORM vs. GDPR):** a WORM-megőrzési idő és a kilépői adatmegőrzés/törlés közötti jogi/GDPR-egyeztetés rögzítve.
> - **Verzió/hivatkozás-egységesítés:** a `9. Üzemeltetési forgatókönyvek` és az ellenőrzőlista összhangba hozva a v4.7-tel.

> **Kinek szól:** kollégáknak, akik a v1–v3 kisokönyvek alapján most végig akarják csinálni a teljes rendszert egy kis cégben.
> **Mit tanulsz:** a rendszer felépítését időbeli sorrendben: a tervezéstől a napi üzemeltetésig.
> **Verzió:** 4.7 · **Dátum:** 2026-12-24
> **Támogatott OS-platform (példa):** RHEL 9 / Rocky Linux 9 / AlmaLinux 9 (a parancsok `dnf`-re és `systemd`-re épülnek; élesítés előtt tesztkörnyezetben ellenőrizd!).
> **Megjegyzés a költség–haszonról (TCO):** 10 fős cégnél a saját FreeIPA + Kerberos NFSv4 + XFS kvóta magas üzemeltetési fegyelmet igényel. Csak akkor válaszd, ha van belső Linux-kompetencia **vagy** külső rendszergazdai (MSP) támogatási szerződés.
>
> **Hogyan olvasd:** a fázisokat sorrendben csináld. Minden lépésnél fel van tüntetve, hogy **hol** kell módosítani:
>
> | Jelölés | Jelentés |
> |---|---|
> | **[IPA]** | Az IPA-szerveren (`ipa01`) parancssorban, vagy az IPA webes felületén módosítasz. Ez a rendszer központi adatbázisa. |
> | **[FS]** | A fájlszerveren (`fs01`) módosítasz. Ide tartoznak a lemezek, a mappák, a kvóták és az NFS. |
> | **[KLIENS]** | Egy munkaállomáson (például `ws-nagy-anna`) módosítasz. |
>
> A webes felület (GUI) mindig **[IPA]**, akkor is, ha a böngészőből csinálod. A böngésző nem a fájlszerver vagy a munkaállomás.

---

## <a id="tartalomjegyzek"></a>Tartalomjegyzék

- [0. A cég, akiről szól a tananyag](#0-ceg)
  - [0.1 Dolgozók és szerepek](#0-1-dolgozok)
  - [0.2 Gépek](#0-2-gepek)
  - [0.3 Kvóta-tervezés](#0-3-kvota)
- [1. Fázisok áttekintése](#1-fazisok)
- [F0 – Tervezés (papíron, gépek nélkül)](#f0-tervezes)
- [F1 – Alap OS, hálózat, idő, DNS](#f1-alap-os)
- [F2 – FreeIPA telepítése](#f2-ipa-telepites)
- [F3 – IPA alapbeállítás, jelszópolitika, vészhelyzeti admin](#f3-ipa-alap)
- [F4 – Csoportok](#f4-csoportok)
- [F5 – Felhasználók (idempotens import, kezdőjelszó-kiosztás)](#f5-felhasznalok)
- [F6 – Fájlszerver csatlakozik az IPA-hoz](#f6-fs-join)
- [F7 – Munkaállomások csatlakoznak](#f7-kliens-join)
- [F8 – Gépcsoportok ellenőrzése](#f8-hostgroups)
- [F9 – Fájlszerver: lemez, XFS, prjquota](#f9-lemez-xfs)
- [F10 – Könyvtárfa, jogok, kvóták](#f10-jogok-kvotak)
- [F11 – NFS export, idmap, Kerberos](#f11-nfs-krb5)
- [F12 – Automount térképek](#f12-automount)
- [F13 – Mappa-automatizálás (keytab + cron)](#f13-cron)
- [F14 – Kliens-tesztek (pozitív és negatív)](#f14-kliens-teszt)
- [F15 – Sudo-szabályok](#f15-sudo)
- [F16 – HBAC-szabályok, `allow_all` tiltása](#f16-hbac)
- [F17 – Mentés, off-site, visszaállítási próba (`restic`)](#f17-mentes)
- [F18 – Dokumentáció, átadás, szeparált vészhelyzeti borítékok](#f18-dokumentacio)
- [9. Üzemeltetési forgatókönyvek (S1–S6)](#9-forgato)
- [10. Tanulságok összefoglalása](#10-tanulsagok)
- [11. Összesítő ellenőrzőlista](#11-checklist)

---

## <a id="0-ceg"></a>0. A cég, akiről szól a tananyag

**Példa Kft.** – tíz fős, kis irodai cég. Az ügyvezetés a cég igazgatója, aki egyben az **egyetlen belső rendszergazda** is. Nincs külön IT-osztály.

Ez a helyzet hordozza a tananyag legfontosabb tanulságát: **egy ember nem lehet egyszerre igazgató, rendszergazda és a saját technikai helyettesítése.** A vészhelyzeti boríték őrzője **nem** technikai helyettes: ezért a cég szerződést köt egy **külső rendszergazdai partnerrel (MSP)** vagy kijelöl egy tesztelt, hozzáféréssel rendelkező technikai helyettest.

### <a id="0-1-dolgozok"></a>0.1 Dolgozók és szerepek

| # | Login | Név | Beosztás | Csoportok |
|---|---|---|---|---|
| 1 | `nagy.anna` | Nagy Anna | Igazgató (napi fiók) | `dolgozok`, `vezetoseg` |
| 2 | `varga.eszter` | Varga Eszter | Pénzügyi vezető | `dolgozok`, `penzugy`, `vezetoseg` |
| 3 | `fekete.gabor` | Fekete Gábor | Pénzügyi asszisztens | `dolgozok`, `penzugy` |
| 4 | `szabo.mark` | Szabó Márk | Értékesítési vezető | `dolgozok`, `ertekesites` |
| 5 | `toth.reka` | Tóth Réka | Értékesítő | `dolgozok`, `ertekesites` |
| 6 | `lakatos.dora` | Lakatos Dóra | Marketing vezető | `dolgozok`, `marketing` |
| 7 | `kiss.bence` | Kiss Bence | Grafikus, marketing | `dolgozok`, `marketing` |
| 8 | `molnar.adam` | Molnár Ádám | Ügyfélszolgálati vezető | `dolgozok`, `ugyfelszolgalat` |
| 9 | `papp.lilla` | Papp Lilla | Ügyfélszolgálati munkatárs | `dolgozok`, `ugyfelszolgalat` |
| 10 | `horvath.zsolt` | Horváth Zsolt | Logisztikai ügyintéző | `dolgozok`, `logisztika` |

Speciális (admin és vészhelyzeti) fiókok:

| Login | Mire való | Csoport |
|---|---|---|
| `nagy.anna-adm` | Nagy Anna külön admin fiókja (napi munkára tilos) | `admins` |
| `breakglass-adm` | Vészhelyzeti admin. Normál időben **le van tiltva**. | `admins`, `breakglass` |

> **Összesen az IPA-ban:** 10 dolgozói + 1 admin (`nagy.anna-adm`) + 1 vészhelyzeti (`breakglass-adm`) + a beépített `admin` = **13 fiók**. A `nagy.anna` napi fiók **szándékosan nincs** az `admins` csoportban!

### <a id="0-2-gepek"></a>0.2 Gépek

| Név | Szerep | IP-cím | Megjegyzés |
|---|---|---|---|
| `ipa01.example.com` | FreeIPA-szerver | 192.168.10.10 | Központi azonosítás, DNS, időforrás |
| `fs01.example.com` | Fájlszerver | 192.168.10.20 | `/drive`, `/projects`, `/iroda`, helyi mentés-USB |
| `ws-nagy-anna.example.com` | Igazgatói gép (admin) | 192.168.10.101 | Admin munkaállomás |
| `ws-varga-eszter.example.com` | Munkaállomás | 192.168.10.102 | |
| `ws-fekete-gabor.example.com` | Munkaállomás | 192.168.10.103 | |
| `ws-szabo-mark.example.com` | Munkaállomás | 192.168.10.104 | |
| `ws-toth-reka.example.com` | Munkaállomás | 192.168.10.105 | |
| `ws-lakatos-dora.example.com` | Munkaállomás | 192.168.10.106 | |
| `ws-kiss-bence.example.com` | Munkaállomás | 192.168.10.107 | |
| `ws-molnar-adam.example.com` | Munkaállomás | 192.168.10.108 | |
| `ws-papp-lilla.example.com` | Munkaállomás | 192.168.10.109 | |
| `ws-horvath-zsolt.example.com` | Munkaállomás | 192.168.10.110 | |

A munkaállomások neve a loginból képződik, pontot kötőjelre cserélve: `nagy.anna` → `ws-nagy-anna`.

**Hálózat:** `192.168.10.0/24`, átjáró és DNS-továbbító: `192.168.10.1`.

### <a id="0-3-kvota"></a>0.3 Kvóta-tervezés (fontos számítás)

| Terület | Darab | Egy egység | Összesen |
|---|---|---|---|
| `/drive/<login>` | 10 | 15 GB | 150 GB |
| `/projects` | 1 | 200 GB | 200 GB |
| `/iroda/penzugy` | 1 | 30 GB | 30 GB |
| `/iroda/ertekesites` | 1 | 50 GB | 50 GB |
| `/iroda/marketing` | 1 | 50 GB | 50 GB |
| `/iroda/ugyfelszolgalat` | 1 | 40 GB | 40 GB |
| `/iroda/logisztika` | 1 | 20 GB | 20 GB |
| `/iroda/vezetoseg` | 1 | 10 GB | 10 GB |
| **Összes kvóta** | | | **550 GB** |

**Lemez:** 1 TB (`/dev/sdb`). A kvóták összege (550 GB) a lemez kb. felét adja. A maradék hely a snapshotoknak, a naplóknak és a növekedésnek marad.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="1-fazisok"></a>1. Fázisok áttekintése

| Fázis | Mit csinálsz | Hol | Becsült idő |
|---|---|---|---|
| F0 | Tervezés, döntések, helyettes/MSP SLA | papíron | 1–2 óra |
| F1 | Alap OS, hálózat, idő, DNS | [IPA] [FS] [KLIENS] | 2 óra |
| F2 | FreeIPA telepítése | [IPA] | 1 óra |
| F3 | IPA alapbeállítás, jelszópolitika, vészhelyzeti admin | [IPA] | 1 óra |
| F4 | Csoportok | [IPA] | 30 perc |
| F5 | Felhasználók (idempotens import, kiosztás) | [IPA] + [admin kliens] | 1,5 óra |
| F6 | Fájlszerver csatlakozik az IPA-hoz | [FS] + [IPA] | 1 óra |
| F7 | Munkaállomások csatlakoznak | [KLIENS] + [IPA] | 1 óra |
| F8 | Gépcsoportok ellenőrzése | [IPA] | 15 perc |
| F9 | Lemez, XFS, prjquota | [FS] | 1 óra |
| F10 | Könyvtárfa, jogok, kvóták | [FS] | 1 óra |
| F11 | NFS export, idmap, Kerberos | [FS] + [KLIENS] | 1,5 óra |
| F12 | Automount térképek | [IPA] | 1 óra |
| F13 | Mappa-automatizálás (keytab + cron) | [FS] | 1 óra |
| F14 | Kliens-tesztek (pozitív és negatív) | [KLIENS] + [FS] | 1 óra |
| F15 | Sudo-szabályok | [IPA] | 1 óra |
| F16 | HBAC-szabályok, `allow_all` tiltása | [IPA] | 1 óra |
| F17 | Mentés, off-site, visszaállítási próba (`restic`) | [FS] + [IPA] | 3–4 óra |
| F18 | Dokumentáció, git, borítékok | minden | 1 óra |

Utána: **[S1–S6 üzemeltetési forgatókönyvek](#9-forgato)**.

---

## <a id="f0-tervezes"></a>F0 – Tervezés (papíron, gépek nélkül)

**Hol:** papír, táblázat. **Miért:** a későbbi hibák többsége rossz tervezésből jön.

### F0.1 Döntések

| Kérdés | Döntés | Indok |
|---|---|---|
| Realm / domain | `EXAMPLE.COM` / `example.com` (**élesben a valós domain**) | Egy cég, egy domain |
| Névadás | Login: `vezeteknev.keresztnev`, admin: `+ -adm` | Egyértelmű, keresésbarát |
| Csoportok | Szerep szerint (`penzugy`, `marketing`…) | Jogot csoport kap |
| Kvóta | Lásd 0.3 | Lemez-tervezés |
| Titkosítás | `sec=krb5p` | Hálózaton is titkosított |
| Adminok száma | **Igazgató + tesztelt technikai helyettes/MSP + letiltott vészhelyzeti** | Ne legyen SPOF |
| Mentés | **Verziózott + titkosított + off-site WORM (3-2-1 elv, `restic`)** | Zsarolóvírus/tűz/lopás elleni védelem |
| Retenció | **Off-site: WORM-megőrzési idő + tárhely-költségkeret + GDPR-megjegyzés** | A WORM alatt a régi adat nem törölhető |
| Naplózás | Központi, admin által nem törölhető napló-továbbítás (későbbi bővítés: rsyslog/Loki) | Auditálhatóság |
| Időforrás | `ipa01` külső NTP-forrással (vagy a router NTP-jével) | Kerberos-stabilitás |

### F0.2 Az egyetlen rendszergazda problémája és az MSP SLA

1. A **boríték őrzője** (Varga Eszter, pénzügyi vezető) biztosítja a *szegregációt* (a kulcs nincs az igazgatónál). Tartalék-őrző / távolléti szabály: ha Varga Eszter tartósan távollétben van, a borítékok **kétkulcsos/lepecsételt széfben** vagy írásban kijelölt pénzügyi helyettesnél érhetők el, kizárólag az F0.2 SLA szerint.
2. A **műszaki helyettes** (kijelölt külső MSP vagy belső IT-partner) biztosítja az *üzletmenetet* (van, aki ténylegesen tudja használni a kulcsot).
3. **Vészhelyzeti SLA:** az MSP-szerződésben rögzíteni kell, hogy **ki, mennyi időn belül** (pl. 4 óra) és **milyen írásos jóváhagyással** (pl. Varga Eszter vagy a tartalék-őrző e-mail/aláírása) kapja meg az 1–3. borítékokból a szükséges kulcsot, és hogy a művelet végén a jelszócsere kötelező.

### F0.3 Ellenőrző lista (F0 végére)

- [ ] Gépek IP-címei kiosztva (0.2)
- [ ] Dolgozók listája és csoportjai (0.1)
- [ ] Kvótatervezés kész (0.3)
- [ ] Boríték-őrző, tartalék/széf-szabály **és** technikai helyettes/MSP kijelölve (írásos vészhelyzeti SLA-val)
- [ ] Off-site WORM-tárhely kijelölve, retenciós idő, GDPR-indoklás és költségkeret rögzítve
- [ ] Valós domain és az `ipa01` külső NTP-forrása tisztázva

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f1-alap-os"></a>F1 – Alap OS, hálózat, idő, DNS

**Hol:** **[IPA] [FS] [KLIENS]**

### F1.1 Hosztnév és statikus IP

```bash
# példa: az IPA-szerveren
sudo hostnamectl set-hostname ipa01.example.com

sudo nmcli con mod "Wired connection 1" \
  ipv4.addresses 192.168.10.10/24 \
  ipv4.gateway 192.168.10.1 \
  ipv4.dns 127.0.0.1 \
  ipv4.method manual
sudo nmcli con up "Wired connection 1"
```

A `fs01` és a munkaállomások DNS-e **az IPA-szerver** legyen (`192.168.10.10`), **ne** a router.

### F1.2 Időszinkron (Kerberos-kritikus)

A Kerberos legfeljebb 5 perc eltérést tolerál. Az `ipa01` szerver **külső (vagy router-alapú) időforrást** kap, a kliensek ettől szinkronizálnak.

```bash
sudo dnf install -y chrony
sudo systemctl enable --now chronyd
```

Az **`ipa01`** `/etc/chrony.conf`-jában:

```text
pool 2.pool.ntp.org iburst     # vagy a router NTP-szerver címe
allow 192.168.10.0/24
```

Tűzfal-nyitás kimenő NTP-hez (UDP 123), majd `sudo systemctl restart chronyd`.

Az **`fs01`** és **`[KLIENS]`** gépeken időforrásként az IPA-szervert állítsd be:

```text
server ipa01.example.com iburst
```

Majd `sudo systemctl restart chronyd` és ellenőrzés: `chronyc tracking` (az `ipa01`-en `chronyc sources` mutatja a külső forrást).

### F1.3 Ellenőrzés F1 végén

```bash
hostname -f
ping -c 2 192.168.10.1
chronyc tracking
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f2-ipa-telepites"></a>F2 – FreeIPA telepítése

**Hol:** **[IPA]**

### F2.1 Csomagok és tűzfal

```bash
sudo dnf install -y freeipa-server freeipa-server-dns freeipa-healthcheck
sudo firewall-cmd --permanent --add-service={freeipa-ldap,freeipa-ldaps,dns,kerberos,kpasswd,http,https,ntp}
sudo firewall-cmd --reload
```

### F2.2 A telepítés

```bash
sudo ipa-server-install --setup-dns \
  --realm=EXAMPLE.COM \
  --domain=example.com \
  --forwarder=192.168.10.1 \
  --no-ntp \
  --no-reverse
```

A parancs két jelszót kér (mindkettő **külön** a 2. borítékba kerül!):
- **Directory Manager password**
- **IPA admin password**

### F2.3 Ellenőrzés

```bash
kinit admin
ipa ping
ipa-healthcheck
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f3-ipa-alap"></a>F3 – IPA alapbeállítás, jelszópolitika, vészhelyzeti admin

**Hol:** **[IPA]**

### F3.1 Jelszópolitika

```bash
ipa pwpolicy-mod --minlength=12 --maxlife=90 --history=5 --maxfail=5 --lockouttime=600
ipa pwpolicy-add admins --minlength=16 --maxlife=60 --priority=1
```

### F3.2 A vészhelyzeti admin létrehozása

```bash
ipa user-add breakglass-adm --first=Vesz --last=Admin --random
ipa group-add breakglass --desc="Vészhelyzeti admin – csak borítékolt jelszó"
ipa group-add-member breakglass --users=breakglass-adm
ipa group-add-member admins --users=breakglass-adm
ipa user-disable breakglass-adm
```

> **Titokkezelési szabály:** a `--random` jelszót a parancs **egyszer** írja ki. Azonnal írd az 1. borítékba tett lapra, majd töröld a képernyőt (`clear`). Ne hagyd a terminál-scrollbackben, ne másold chatbe/e-mailbe.

### F3.3 Ellenőrzés

```bash
ipa user-show breakglass-adm | grep -i "account disabled"
# Várt: Account disabled: True
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f4-csoportok"></a>F4 – Csoportok

**Hol:** **[IPA]**

```bash
kinit admin
ipa group-add dolgozok        --desc="Minden munkatárs"
ipa group-add vezetoseg       --desc="Ügyvezetés – igazgató, pénzügyi vezető"
ipa group-add admins          --desc="Rendszergazdák – csak admin feladatra"
ipa group-add penzugy         --desc="Pénzügy"
ipa group-add ertekesites     --desc="Értékesítés"
ipa group-add marketing       --desc="Marketing"
ipa group-add ugyfelszolgalat --desc="Ügyfélszolgálat"
ipa group-add logisztika      --desc="Logisztika"
```

Ellenőrzés (minden csoport legyen POSIX, azaz rendelkezzen `gidnumber`-rel):

```bash
ipa group-find --all --raw | grep -E '^  cn:|gidnumber'
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f5-felhasznalok"></a>F5 – Felhasználók (idempotens import, kezdőjelszó-kiosztás)

**Hol:** **[IPA]** (a kezdőjelszavak kezelése az admin munkaállomáson)

> **Kezdőjelszavak és GDPR-szabály:** az `ipa user-add --random` a jelszót **egyszer** írja ki. Ezért minden létrehozott felhasználónál a jelszót azonnal egy root-only fájlba mentjük (`/root/onboarding/`, 0700 könyvtár, 0600 fájl), majd személyesen (átvételi jegyzőkönyvvel vagy zárt borítékban) adjuk át, és a fájlt a kiosztás után **biztonságosan töröljük** (`shred -u`). A megőrzési idő max. **5 munkanap**.
>
> **Ellenőrzés:** az 5. munkanap végén a `/root/onboarding/` tartalma legyen üres. Ha nem, a fájlok még plaintextben vannak a szerveren: azonnal kiosztani vagy `shred`-elni, és a felhasználóval jelszócserét kérni.

```bash
sudo install -d -m 0700 /root/onboarding
```

### F5.1 Nagy Anna (napi + külön admin fiók)

```bash
# Napi fiók – NINCS az admins csoportban!
pw=$(ipa user-add nagy.anna \
  --first=Anna --last=Nagy \
  --email=anna.nagy@example.com \
  --shell=/bin/bash --random | awk -F': *' '/Random password/{print $2}')
printf '%s\n' "$pw" | sudo tee /root/onboarding/nagy.anna.txt >/dev/null
sudo chmod 600 /root/onboarding/nagy.anna.txt
ipa group-add-member dolgozok  --users=nagy.anna
ipa group-add-member vezetoseg --users=nagy.anna

# Admin fiók – csak rendszergazdai feladatra
pw=$(ipa user-add nagy.anna-adm \
  --first=Anna --last=Nagy-Admin \
  --shell=/bin/bash --random | awk -F': *' '/Random password/{print $2}')
printf '%s\n' "$pw" | sudo tee /root/onboarding/nagy.anna-adm.txt >/dev/null
sudo chmod 600 /root/onboarding/nagy.anna-adm.txt
ipa group-add-member admins --users=nagy.anna-adm
```

### F5.2 A többi kilenc felhasználó (hibatűrő, idempotens szkripttel)

Készítsd el a `users.csv` fájlt az admin munkaállomáson. **Ne használj vesszőt** a nevekben és a mezőkben, mert a CSV-feldolgozás ettől elcsúszik. A `csoportok` mezőben a csoportokat pontosvessző választja el.

```csv
login,keresztnev,vezeteknev,email,csoportok
varga.eszter,Eszter,Varga,eszter.varga@example.com,dolgozok;penzugy;vezetoseg
fekete.gabor,Gábor,Fekete,gabor.fekete@example.com,dolgozok;penzugy
szabo.mark,Márk,Szabó,mark.szabo@example.com,dolgozok;ertekesites
toth.reka,Réka,Tóth,reka.toth@example.com,dolgozok;ertekesites
lakatos.dora,Dóra,Lakatos,dora.lakatos@example.com,dolgozok;marketing
kiss.bence,Bence,Kiss,bence.kiss@example.com,dolgozok;marketing
molnar.adam,Ádám,Molnár,adam.molnar@example.com,dolgozok;ugyfelszolgalat
papp.lilla,Lilla,Papp,lilla.papp@example.com,dolgozok;ugyfelszolgalat
horvath.zsolt,Zsolt,Horváth,zsolt.horvath@example.com,dolgozok;logisztika
```

Idempotens feldolgozás (a `< /dev/null` megakadályozza, hogy az `ipa` parancs a ciklus stdin-jét fogyassza):

```bash
set -euo pipefail
tail -n +2 users.csv | while IFS=, read -r login ker vez email csop; do
  if ipa user-show "$login" >/dev/null 2>&1 </dev/null; then
    echo "[SKIP] Már létezik: $login (jelszó nem íródik újra)"
  else
    echo "[ADD] Létrehozás: $login"
    pw=$(ipa user-add "$login" --first="$ker" --last="$vez" --email="$email" \
      --shell=/bin/bash --random </dev/null | awk -F': *' '/Random password/{print $2}')
    [[ -n "$pw" ]] || { echo "[HIBA] Nincs jelszó: $login"; exit 1; }
    printf '%s\n' "$pw" > "/root/onboarding/$login.txt"
    chmod 600 "/root/onboarding/$login.txt"
  fi
  for g in ${csop//;/ }; do
    ipa group-add-member "$g" --users="$login" </dev/null || echo "[FIGYELEM] Tagság nem állítható be: $g / $login"
  done
done
```

Kiosztás után: `sudo shred -u /root/onboarding/*.txt`, majd `sudo rmdir /root/onboarding`.

### F5.3 Ellenőrzés

```bash
ipa user-find --sizelimit=0 | grep -c "User login"    # Várt: 13 (10 dolgozó + nagy.anna-adm + breakglass-adm + admin)
ipa group-show dolgozok | grep -i members             # Várt: 10 dolgozó
ipa group-show admins | grep -i members               # Várt: admin, nagy.anna-adm, breakglass-adm
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f6-fs-join"></a>F6 – Fájlszerver csatlakozik az IPA-hoz

**Hol:** **[FS]** + **[IPA]**

```bash
# [FS] – kliens telepítés és csatlakozás
sudo dnf install -y ipa-client
sudo ipa-client-install --mkhomedir \
  --domain=example.com \
  --realm=EXAMPLE.COM \
  --server=ipa01.example.com \
  --principal=admin

# [IPA] – a service és a jogosult host (fs01) összekapcsolása
ipa service-add nfs/fs01.example.com
ipa service-add-host nfs/fs01.example.com --hosts=fs01.example.com
ipa hostgroup-add hg-servers --desc="Szerverek – ipa01, fs01"
ipa hostgroup-add-member hg-servers --hosts=fs01.example.com --hosts=ipa01.example.com

# [FS] – a keytab lekérése adminisztrátori hitelesítéssel
kinit admin
sudo ipa-getkeytab -s ipa01.example.com \
  -p nfs/fs01.example.com -k /etc/krb5.keytab
sudo klist -k /etc/krb5.keytab | grep nfs
kdestroy
```

> **Hibaelhárítás:** ha az `ipa-getkeytab` „Insufficient access” hibát ad, ellenőrizd az `ipa service-show nfs/fs01.example.com` kimenetében a `Managed by` sorát (várt: `fs01.example.com`). Ha a `kinit admin` nem sikerül, a jelszó lejárt vagy zárolt: ellenőrizd az `ipa user-show admin` kimenetét.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f7-kliens-join"></a>F7 – Munkaállomások csatlakoznak

**Hol:** **[KLIENS]** + **[IPA]**

Minden munkaállomáson:

```bash
sudo dnf install -y ipa-client
sudo ipa-client-install --mkhomedir \
  --domain=example.com \
  --realm=EXAMPLE.COM \
  --server=ipa01.example.com \
  --principal=admin
```

Hostgroup-tagság **[IPA]** (mind a **10** munkaállomással, `fekete.gabor`-t is beleértve!):

```bash
ipa hostgroup-add hg-workstations --desc="Munkaállomások"
ipa hostgroup-add-member hg-workstations --hosts={ws-nagy-anna.example.com,ws-varga-eszter.example.com,ws-fekete-gabor.example.com,ws-szabo-mark.example.com,ws-toth-reka.example.com,ws-lakatos-dora.example.com,ws-kiss-bence.example.com,ws-molnar-adam.example.com,ws-papp-lilla.example.com,ws-horvath-zsolt.example.com}

ipa hostgroup-add hg-admin-workstations --desc="Admin munkaállomás – teljes sudo csak itt"
ipa hostgroup-add-member hg-admin-workstations --hosts=ws-nagy-anna.example.com
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f8-hostgroups"></a>F8 – Gépcsoportok ellenőrzése

**Hol:** **[IPA]**

```bash
ipa hostgroup-show hg-servers
ipa hostgroup-show hg-workstations
ipa hostgroup-show hg-admin-workstations
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f9-lemez-xfs"></a>F9 – Fájlszerver: lemez, XFS, prjquota

**Hol:** **[FS]**

> **Adatvédelmi figyelmeztetés:** a partícionálás és az `mkfs.xfs` minden korábbi adatot töröl a `/dev/sdb` lemezen. A szkript **először** ellenőriz: ha a `/dev/sdb1` már XFS, sem partíció, sem formázás nem fut le. Ha nem, a törlés előtt be kell gépelned az `IGEN` szót.

```bash
if [[ -b /dev/sdb1 ]] && sudo blkid -s TYPE -o value /dev/sdb1 | grep -q xfs; then
  echo "[FIGYELEM] /dev/sdb1 már XFS – partícionálás és formázás kihagyva"
else
  echo "FIGYELEM: a /dev/sdb lemez minden tartalma törlődik."
  read -rp "Biztosan folytatod? Írd be pontosan: IGEN  > " c
  [[ "$c" == "IGEN" ]] || { echo "Megszakítva."; exit 1; }
  sudo parted -s /dev/sdb mklabel gpt mkpart primary xfs 0% 100%
  sudo partprobe /dev/sdb
  sudo mkfs.xfs /dev/sdb1
fi

sudo mkdir -p /srv/share
UUID=$(sudo blkid -s UUID -o value /dev/sdb1)
grep -q "UUID=$UUID " /etc/fstab || echo "UUID=$UUID /srv/share xfs defaults,prjquota 0 0" | sudo tee -a /etc/fstab
sudo mount -a
mount | grep /srv/share
```

`/etc/projid` és `/etc/projects` (**idempotens**: csak akkor írja, ha a bejegyzés még nincs benne, így az F13 által hozzáadott `/drive` leképezéseket nem törli):

```bash
sudo touch /etc/projid /etc/projects
add_once() { grep -qxF "$2" "$1" || echo "$2" | sudo tee -a "$1" >/dev/null; }

add_once /etc/projid projects:900
add_once /etc/projid iroda-penzugy:202001
add_once /etc/projid iroda-ertekesites:202002
add_once /etc/projid iroda-marketing:202003
add_once /etc/projid iroda-ugyfelszolgalat:202004
add_once /etc/projid iroda-logisztika:202005
add_once /etc/projid iroda-vezetoseg:202006

add_once /etc/projects 900:/srv/share/projects
add_once /etc/projects 202001:/srv/share/iroda/penzugy
add_once /etc/projects 202002:/srv/share/iroda/ertekesites
add_once /etc/projects 202003:/srv/share/iroda/marketing
add_once /etc/projects 202004:/srv/share/iroda/ugyfelszolgalat
add_once /etc/projects 202005:/srv/share/iroda/logisztika
add_once /etc/projects 202006:/srv/share/iroda/vezetoseg
```

> **Projekt-ID tartományok (foglalás):** `900` és `202001–202006` a közös mappákhoz; `300000–399999` a `/drive/<login>` mappákhoz (lásd F13). Új projekt csak az adott tartományból kapjon azonosítót.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f10-jogok-kvotak"></a>F10 – Könyvtárfa, jogok, kvóták

**Hol:** **[FS]**

```bash
sudo mkdir -p /srv/share/{drive,projects,iroda}

# /projects – közös mappa sticky bittel
sudo chown root:dolgozok /srv/share/projects
sudo chmod 2770 /srv/share/projects
sudo setfacl -d -m g:dolgozok:rwx /srv/share/projects
sudo setfacl    -m g:dolgozok:rwx /srv/share/projects
sudo chmod +t /srv/share/projects
sudo xfs_quota -x -c 'project -s projects' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=200g projects' /srv/share

# /iroda/* – csoportmappák
for pair in penzugy:30g ertekesites:50g marketing:50g ugyfelszolgalat:40g logisztika:20g vezetoseg:10g; do
  g=${pair%%:*}; q=${pair##*:}
  sudo mkdir -p /srv/share/iroda/$g
  sudo chown root:$g /srv/share/iroda/$g
  sudo chmod 2770 /srv/share/iroda/$g
  sudo setfacl -d -m g:$g:rwx /srv/share/iroda/$g
  sudo setfacl    -m g:$g:rwx /srv/share/iroda/$g
  sudo xfs_quota -x -c "project -s iroda-$g" /srv/share
  sudo xfs_quota -x -c "limit -p bhard=$q iroda-$g" /srv/share
done

# /drive gyökér
sudo chmod 0755 /srv/share/drive
```

> **Mit jelent a sticky bit (`+t`) a `/projects` mappán?** Közös mappában bárki írhat (rwx a `dolgozok` csoportnak), de a `+t` miatt **csak a fájl tulajdonosa** törölheti vagy nevezheti át a saját fájlját. Így Fekete Gábor nem tudja véletlenül törölni Szabó Márk anyagait. Ha a csapat teljes törlési jogot kap, a `+t` elhagyható, de ez a kockázat a csoport minden tagját érinti.

Ellenőrzés:

```bash
sudo xfs_quota -x -c 'report -p -h' /srv/share
ls -ld /srv/share/projects /srv/share/iroda/*
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f11-nfs-krb5"></a>F11 – NFS export, idmap, Kerberos

**Hol:** **[FS]** (+ kliens-előfeltételek **[KLIENS]** gépeken)

### F11.1 /etc/exports (egyértelmű NFSv4 pseudo-root + almegosztások)

```bash
sudo tee /etc/exports <<'EOF'
/srv/share          *.example.com(rw,sec=krb5p,root_squash,fsid=0,crossmnt,no_subtree_check)
/srv/share/drive    *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
/srv/share/projects *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
/srv/share/iroda    *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
EOF
sudo exportfs -ra
sudo exportfs -v
```

### F11.2 Tűzfal és SELinux [FS]

Tiszta **NFSv4** esetén az `nfs` szolgáltatás (TCP 2049) elégséges; a `mountd` és `rpc-bind` csak régebbi NFSv3-kompatibilitásnál kell:

```bash
sudo firewall-cmd --permanent --add-service=nfs
sudo firewall-cmd --reload

# SELinux: a fájlcímkéket és a megosztási logikai kapcsolót állítjuk be.
# A semanage -a először új szabályt ad; ha már létezik, a -m módosítja (idempotens).
sudo semanage fcontext -a -t public_content_rw_t "/srv/share(/.*)?" 2>/dev/null || \
  sudo semanage fcontext -m -t public_content_rw_t "/srv/share(/.*)?"
sudo restorecon -Rv /srv/share >/dev/null
sudo setsebool -P nfs_export_all_rw on
sudo ausearch -m avc -ts recent | tail -n 5
```

> **Megjegyzés:** a `nfs_export_all_rw` boolean az összes NFS-exportra érvényes a gépen. Ha később más exportot is hozol létre, ellenőrizd, hogy az is csak a kívánt mappát érintse.

### F11.3 Idmap domain [FS] és [KLIENS]

```bash
sudo tee /etc/idmapd.conf <<'EOF'
[General]
Domain = example.com
EOF
sudo systemctl restart nfs-idmapd
```

### F11.4 Szolgáltatások [FS]

```bash
sudo dnf install -y nfs-utils gssproxy
sudo systemctl enable --now gssproxy nfs-server nfs-idmapd
```

### F11.5 Kliens-előfeltételek [KLIENS] (minden munkaállomáson)

```bash
sudo dnf install -y nfs-utils
sudo systemctl enable --now rpc-gssd nfs-idmapd
sudo klist -k /etc/krb5.keytab | grep host/
```

**Gyors hibakeresés `krb5p` csatoláshoz:** ha „Permission denied” vagy „access denied by server” jön, nézd meg:
- `[KLIENS]` `sudo journalctl -u rpc-gssd -n 30 --no-pager`
- `[FS]` `sudo journalctl -u gssproxy -u nfs-server -n 30 --no-pager`

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f12-automount"></a>F12 – Automount térképek

**Hol:** **[IPA]**

```bash
ipa automountlocation-add default
ipa automountmap-add default auto.drive
ipa automountmap-add default auto.iroda

ipa automountkey-add default auto.master --key=/drive --info=auto.drive
ipa automountkey-add default auto.master --key=/iroda --info=auto.iroda
ipa automountkey-add default auto.master --key=/projects \
  --info="-fstype=nfs4,rw,sec=krb5p fs01.example.com:/projects"

ipa automountkey-add default auto.drive --key='*' \
  --info="-fstype=nfs4,rw,sec=krb5p fs01.example.com:/drive/&"
ipa automountkey-add default auto.iroda --key='*' \
  --info="-fstype=nfs4,rw,sec=krb5p fs01.example.com:/iroda/&"
```

> **Ismert korlát (wildcard-térkép):** a `*` kulcs miatt az `ls /drive` és az `ls /iroda` **üres listát** mutat, mert az automount csak a ténylegesen kért nevet csatolja. Ez normális viselkedés, nem hiba. A felhasználó a `cd /drive/$USER` paranccsal éri el a saját mappát.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f13-cron"></a>F13 – Mappa-automatizálás (keytab + cron)

**Hol:** **[FS]**

A `cron` nem rendelkezik interaktív Kerberos-jeggyel. A szkript ezért a fájlszerver **host principal** kulcsával kér jegyet (`host/fs01.example.com`).

> **Tudatos döntés és kockázat:** a host-kulcs a root számára olvasható `/etc/krb5.keytab`-ban van. Ezzel a szkript a felhasználólistát olvassa az IPA-ból, de nem módosít az IPA-ban. Ha a fájlszerver root-jogosultsága kompromittálódik, a host-kulcs is kiszivárog, ezért a fájlszerver védelme (SSH-kulcs, MFA, frissítések) kiemelten fontos.

A szkript explicit lekéri az `uidnumber` és a `gidnumber` értékét is (nem feltételezi, hogy `uid == gid`), és külön `300000 + uid` projekt-azonosító tartományt használ ütközésvizsgálattal, mind az azonosítóra, mind a projektnévre.

### F13.1 Keytab ellenőrzés

```bash
# [FS]
sudo klist -k /etc/krb5.keytab | grep host/fs01.example.com
```

### F13.2 A nem-interaktív szkript (`/usr/local/sbin/drive-provision.sh`) [FS]

```bash
sudo tee /usr/local/sbin/drive-provision.sh <<'EOF'
#!/usr/bin/env bash
# drive-provision.sh – /drive mappa és 15 GB kvóta az IPA-felhasználókhoz
set -euo pipefail

BASE=/srv/share/drive
MOUNT=/srv/share
QUOTA=15g
DRY=${1:-}
KRB5CCNAME=/tmp/krb5cc_drive_provision
HOST_FQDN="fs01.example.com"

mountpoint -q "$MOUNT" || { echo "[HIBA] $MOUNT nincs csatolva"; exit 1; }

export KRB5CCNAME
cleanup() { kdestroy -c "$KRB5CCNAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

kinit -k -t /etc/krb5.keytab "host/$HOST_FQDN"

ipa user-find --sizelimit=0 --raw \
  | awk -F': ' '
      /^  uid:/{if (u!="") print u, uid, gid; u=$2; uid=""; gid=""}
      /^  uidnumber:/{uid=$2}
      /^  gidnumber:/{gid=$2}
      END{if (u!="") print u, uid, gid}
    ' \
  | while read -r login uid gid; do
      [[ "$login" == "admin" || "$login" == *-adm ]] && continue
      [[ -n "$uid" && -n "$gid" ]] || { echo "[FIGYELEM] Hiányzó uid/gid: $login"; continue; }

      dir="$BASE/$login"
      pid=$((300000 + uid))
      name="drive-$login"

      [[ -d "$dir" ]] && continue

      # Ütközésvizsgálat: az azonosító és a projektnév nem lehet más mappához rendelve
      if grep -q "^$pid:" /etc/projects && ! grep -q "^$pid:$dir$" /etc/projects; then
        echo "[HIBA] Projekt-azonosító ütközés: $pid ($login) – kézi ellenőrzés kell"
        exit 1
      fi
      if grep -q "^$name:" /etc/projid && ! grep -q "^$name:$pid$" /etc/projid; then
        echo "[HIBA] Projektnév ütközés: $name – kézi ellenőrzés kell"
        exit 1
      fi

      echo "Új /drive mappa: $login (uid=$uid, gid=$gid, projekt=$pid)"
      [[ "$DRY" == "--dry-run" ]] && continue

      mkdir -p "$dir"
      chown "$uid:$gid" "$dir"
      chmod 0700 "$dir"

      grep -q "^$name:" /etc/projid   || echo "$name:$pid" >> /etc/projid
      grep -q "^$pid:"  /etc/projects || echo "$pid:$dir"  >> /etc/projects

      xfs_quota -x -c "project -s $name" "$MOUNT"
      xfs_quota -x -c "limit -p bhard=$QUOTA $name" "$MOUNT"
    done
EOF

sudo chmod 0750 /usr/local/sbin/drive-provision.sh
sudo /usr/local/sbin/drive-provision.sh --dry-run
sudo /usr/local/sbin/drive-provision.sh
echo '0 2 * * * root /usr/local/sbin/drive-provision.sh >> /var/log/drive-provision.log 2>&1' \
  | sudo tee /etc/cron.d/drive-provision
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f14-kliens-teszt"></a>F14 – Kliens-tesztek (pozitív és negatív)

**Hol:** **[KLIENS]** és **[FS]**

Mivel az [F13](#f13-cron) már lefutott, minden felhasználó `/drive/<login>` mappája készen áll. Tesztelj pozitív és negatív irányban:

```bash
# [KLIENS] – papp.lilla (ügyfélszolgálat)
sudo sss_cache -E
cd /drive/$USER && echo "teszt $(date)" > proba.txt
ls /projects
ls /iroda/ugyfelszolgalat    # SIKERES kell legyen
ls /iroda/penzugy            # Permission denied kell legyen!
```

Első belépési teszt: ellenőrizd, hogy a kezdőjelszó-csere (F5) kötelező-e, és a csere után a belépés működik.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f15-sudo"></a>F15 – Sudo-szabályok

**Hol:** **[IPA]**

```bash
ipa sudorule-add sudo-admin-full \
  --desc="Teljes root – admin munkaállomás és szerverek – felülvizsgálat: 2027-06" \
  --cmdcat=all
ipa sudorule-add-host sudo-admin-full --hostgroups=hg-servers
ipa sudorule-add-host sudo-admin-full --hostgroups=hg-admin-workstations
ipa sudorule-add-user sudo-admin-full --groups=admins
ipa sudorule-add-user sudo-admin-full --groups=breakglass
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f16-hbac"></a>F16 – HBAC-szabályok, `allow_all` tiltása

**Hol:** **[IPA]**

> **Fontos:** a `sudo` külön PAM-szolgáltatás. Ha a HBAC-szabály nem engedi a `sudo` szolgáltatást, az admin a helyes jelszóval is „Permission denied” hibát kap az `allow_all` tiltása után.

```bash
ipa hbacrule-add hbac-dolgozok-ws --desc="Dolgozók belépése munkaállomásra"
ipa hbacrule-add-user hbac-dolgozok-ws --groups=dolgozok
ipa hbacrule-add-host hbac-dolgozok-ws --hostgroups=hg-workstations
ipa hbacrule-add-service hbac-dolgozok-ws --hbacsvcs=gdm-password --hbacsvcs=login
ipa hbacrule-enable hbac-dolgozok-ws

ipa hbacrule-add hbac-admins-server --desc="Admin belépés szerverekre és admin gépre"
ipa hbacrule-add-user hbac-admins-server --groups=admins
ipa hbacrule-add-host hbac-admins-server --hostgroups=hg-servers
ipa hbacrule-add-host hbac-admins-server --hostgroups=hg-admin-workstations
ipa hbacrule-add-service hbac-admins-server --hbacsvcs=sshd --hbacsvcs=login --hbacsvcs=gdm-password --hbacsvcs=sudo
ipa hbacrule-enable hbac-admins-server

# Tesztek az allow_all tiltása ELŐTT
ipa hbactest --user=papp.lilla --host=ws-papp-lilla.example.com --service=gdm-password   # True
ipa hbactest --user=papp.lilla --host=fs01.example.com --service=sshd                    # False
ipa hbactest --user=nagy.anna-adm --host=fs01.example.com --service=sshd                 # True
ipa hbactest --user=nagy.anna-adm --host=ws-nagy-anna.example.com --service=sudo         # True
ipa hbactest --user=nagy.anna-adm --host=fs01.example.com --service=sudo                 # True
ipa hbactest --user=papp.lilla --host=fs01.example.com --service=sudo                    # False
ipa hbactest --user=nagy.anna --host=fs01.example.com --service=sudo                     # False
ipa user-show breakglass-adm | grep -i "account disabled"                                # True

# Csak ha minden teszt rendben van:
ipa hbacrule-disable allow_all
```

Az `allow_all` tiltása után **valós belépéssel is** tesztelj: admin fiókkal `sudo -l` a fájlszerveren, dolgozói fiókkal sikertelen SSH a fájlszerverre.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f17-mentes"></a>F17 – Mentés, off-site, visszaállítási próba (`restic`)

**Hol:** **[FS]** és **[IPA]**

> **Miért `restic` és nem `rsync --delete` USB-re?**
> Zsarolóvírus vagy véletlen törlés esetén az `rsync --delete` a jó mentést is letörli, a titkosítatlan USB pedig lopás/tűz esetén adatvédelmi (GDPR) incidens.

### <a id="f17-0-restic-alapok"></a>F17.0 `restic` gyorstalpaló

| Fogalom | Mit jelent a gyakorlatban? |
|---|---|
| **Repository (`repo`)** | Titkosított, deduplikált mentéstár (helyi LUKS-USB: `/mnt/backup/restic-fs01`, vagy felhős S3). |
| **Snapshot** | Egy adott időpontban készült „fénykép” a `/srv/share` állapotáról. |
| **Retention (`forget`)** | Megőrzési szabály: 14 napi, 8 heti, 6 havi snapshot. |
| **Prune (`--prune`)** | Ténylegesen felszabadítja a már felesleges blokkokat. |
| **WORM / Object Lock** | Felhős tárhely-szabály, amely időzárral megakadályozza a fájlok törlését vagy felülírását, még kompromittált kulcs esetén is. A lejárat előtt a régi adat nem törölhető, ezért a megőrzési időt és a költségkeretet előre meg kell tervezni. |

### F17.1 Telepítés, környezet és jelszófájlok [FS]

```bash
sudo dnf install -y restic
sudo install -d -m 0700 /etc/restic

sudo sh -c 'openssl rand -base64 32 > /etc/restic/fs01.pass'
sudo chmod 0600 /etc/restic/fs01.pass

sudo tee /etc/restic/fs01.env <<'EOF'
RESTIC_REPOSITORY=/mnt/backup/restic-fs01
RESTIC_PASSWORD_FILE=/etc/restic/fs01.pass
EOF
sudo chmod 0600 /etc/restic/fs01.env
```

> **Másolat a 3. borítékba:** az `/etc/restic/fs01.pass` tartalmát írd át a 3. borítékba **most**, és jegyezd be, hogy a másolat létezik. A fájlszerver elvesztése esetén ennek nélkül a helyi mentés olvashatatlan.

A USB-t a mentés előtt csatolni kell. A repó **egyszeri** inicializálása (csak új, üres célkönyvtáron!):

```bash
sudo mountpoint -q /mnt/backup || { echo "Csatold a LUKS-USB-t: /mnt/backup"; exit 1; }
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic init'
```

### F17.2 Napi mentés és heti integritásellenőrzés (cron) [FS]

A napi mentés **nem indul**, ha a USB nincs csatolva. Ezzel a szkript nem írhat csendben a rendszerlemezre:

```bash
sudo tee /usr/local/sbin/fs01-backup.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

mountpoint -q /mnt/backup || { echo "[HIBA] /mnt/backup nincs csatolva – mentés kihagyva"; exit 1; }

set -a; . /etc/restic/fs01.env; set +a

restic backup /srv/share --tag daily
restic forget --keep-daily 14 --keep-weekly 8 --keep-monthly 6 --prune
EOF
sudo chmod 0750 /usr/local/sbin/fs01-backup.sh

echo '0 3 * * * root /usr/local/sbin/fs01-backup.sh >> /var/log/fs01-backup.log 2>&1' \
  | sudo tee /etc/cron.d/fs01-backup

# Heti integritásellenőrzés (I/O-igényes, ezért külön, vasárnap)
echo '0 5 * * 0 root mountpoint -q /mnt/backup && bash -c "set -a; . /etc/restic/fs01.env; set +a; restic check" >> /var/log/fs01-check.log 2>&1' \
  | sudo tee /etc/cron.d/fs01-check
```

### F17.3 Off-site (másodlagos) másolat és valódi immutabilitás [FS]

**Fontos biztonsági elv:** a kliensoldali `append-only` kulcs önmagában nem elég, ha a támadó megszerzi a tárhely adminisztrációs fiókját. Valódi ransomware-védelemhez **S3 Object Lock (WORM / Compliance mód)** kell, külön, elzárt admin fiókkal.

**Retenciós elv:** WORM alatt a `forget --prune` nem tud régi adatot törölni, ezért a tárhely folyamatosan nő. Ezt a szolgáltatóval előre rögzített megőrzési idő (pl. 90 nap) és havi költségfigyelés kezeli. A havi snapshot-szám és a tárhely-méret a negyedéves S6 felülvizsgálat része.

```bash
sudo tee /etc/restic/fs01-offsite.env <<'EOF'
RESTIC_REPOSITORY=s3:https://s3.szolgaltato.example/cegbackup/restic-fs01
AWS_ACCESS_KEY_ID=WORM_KULCS
AWS_SECRET_ACCESS_KEY=WORM_TITOK
EOF
sudo chmod 0600 /etc/restic/fs01-offsite.env

sudo sh -c 'openssl rand -base64 32 > /etc/restic/fs01-offsite.pass'
sudo chmod 0600 /etc/restic/fs01-offsite.pass
```

> **Másolat a 3. borítékba:** a `fs01-offsite.pass` és a `fs01-offsite.env` AWS-kulcsai is kerüljenek a 3. borítékba.

A másodlagos repó egyszeri inicializálása:

```bash
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass init'
```

**Heti szinkron** (vasárnap 04:30). A `restic copy` kapcsolóit explicit adjuk meg, nem környezeti változóként, így nem függ a verziótól:

```bash
sudo tee /usr/local/sbin/fs01-offsite-sync.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

mountpoint -q /mnt/backup || { echo "[HIBA] /mnt/backup nincs csatolva – szinkron kihagyva"; exit 1; }

set -a; . /etc/restic/fs01-offsite.env; set +a

restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass \
  copy \
  --from-repo /mnt/backup/restic-fs01 \
  --from-password-file /etc/restic/fs01.pass

restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass check
EOF
sudo chmod 0750 /usr/local/sbin/fs01-offsite-sync.sh

echo '30 4 * * 0 root /usr/local/sbin/fs01-offsite-sync.sh >> /var/log/fs01-offsite.log 2>&1' \
  | sudo tee /etc/cron.d/fs01-offsite
```

> **Ellenőrzés:** a szinkron után `sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass snapshots --latest 1'` mutassa a legutóbbi snapshotot. Ha nem, a `/var/log/fs01-offsite.log` tartalmát nézd meg.

### F17.4 IPA-mentés (titkosítva) és korlátozott `backupcopy` átadás [IPA] + [FS]

Előbb készítsd el a korlátozott `backupcopy` fiókot az **`fs01`** gépen (csak az `/mnt/backup/ipa` könyvtárba írhat, kulcsos SSH-val, shell/parancs-korlátozással):

```bash
# [FS] – egyszeri beállítás
sudo useradd -r -m -d /var/lib/backupcopy -s /bin/sh backupcopy
sudo install -d -m 0750 -o backupcopy -g backupcopy /mnt/backup/ipa
sudo install -d -m 0700 -o backupcopy -g backupcopy /var/lib/backupcopy/.ssh
# A /var/lib/backupcopy/.ssh/authorized_keys fájlba csak az ipa01 kulcsa kerüljön, pl.:
# command="internal-sftp",no-port-forwarding,no-X11-forwarding,no-agent-forwarding ssh-ed25519 AAAA... ipa-backup
```

Az IPA-mentés **az `ipa01`-en** készül. A titkosító jelszó a **3. borítékból** származik, és csak a futtatás idejére létezik egy root-only fájlban. A titkosított archívum a fájlszerver USB-jére kerül `scp`-vel:

```bash
# [IPA] – 1. Az IPA mentése
sudo ipa-backup
LATEST=$(sudo bash -c 'ls -td /var/lib/ipa/backup/ipa-full-* | head -n 1')
echo "Mentés: $LATEST"

# 2. Ideiglenes jelszófájl a 3. borítékból
sudo install -m 0600 /dev/null /root/ipa-backup.pass
sudo bash -c 'read -rsp "IPA-mentési jelszó (3. boríték): " P; echo; printf "%s" "$P" > /root/ipa-backup.pass; unset P'

# 3. Titkosított archívum készítése
OUT="/root/ipa-backup-$(date +%F).tar.gz.gpg"
sudo bash -c "tar -C \"$(dirname "$LATEST")\" -czf - \"$(basename "$LATEST")\" | \
  gpg --symmetric --cipher-algo AES256 --batch --pinentry-mode loopback \
  --passphrase-file /root/ipa-backup.pass -o \"$OUT\""

# 4. A jelszófájl azonnali törlése
sudo shred -u /root/ipa-backup.pass

# 5. Átmásolás a fájlszerver mentés-USB-jére (kulcsos, korlátozott fiókkal)
scp -i /root/.ssh/id_ipa_backup "$OUT" backupcopy@fs01.example.com:/mnt/backup/ipa/

# 6. Ellenőrzés, majd a helyi másolat törlése
ssh -i /root/.ssh/id_ipa_backup backupcopy@fs01.example.com 'ls -lh /mnt/backup/ipa/' && sudo rm -f "$OUT"
```

> **Miért nincs a jelszó a fájlszerveren?** Ha az IPA-mentés jelszava a fájlszerveren van, a fájlszerver root-kompromittálódása az IPA-mentést is olvashatóvá teszi. A jelszó csak a 3. borítékban és a futtatás idejére létezik.

### F17.5 Mindennapi `restic` parancsok, hibakeresés és smoke-test [FS]

```bash
# Helyi repó snapshotok és visszaállítási próba (nem írja felül az éles adatot)
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic snapshots'
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic restore latest --target /tmp/restore-test --include /srv/share/projects/teszt.txt'
ls -l /tmp/restore-test/srv/share/projects/teszt.txt

# Off-site visszaállítási próba (negyedévente kötelező, S6)
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass snapshots --latest 1'
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass restore latest --target /tmp/restore-offsite-test --include /srv/share/projects/teszt.txt'
```

**5 soros smoke-test (élesítés és minden frissítés után):**

```bash
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic snapshots --latest 1'
sudo grep -i "error\|fatal" /var/log/fs01-backup.log || echo "Nincs hiba a napi logban"
sudo grep -i "error\|fatal" /var/log/fs01-check.log  || echo "Nincs hiba a heti check logban"
ls -lh /mnt/backup/ipa/ipa-backup-*.tar.gz.gpg | tail -n 1
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass snapshots --latest 1'
```

**Tömör hibakeresési mátrix:**

| Tünet | Valószínű ok | Első lépés |
|---|---|---|
| `repository is already locked` | Megszakadt korábbi futás | Ellenőrizd `ps aux \| grep restic`, majd `restic unlock` |
| `copy` flag/verzióhiba | Eltérő `restic` verzió | Ellenőrizd `restic version`, teszteld a `copy` kapcsolókat kis repón |
| `prune` figyelmeztetés WORM alatt | Immutabilitási zár aktív | Normális, ha a WORM-retenció még nem járt le; figyeld a tárhely-költséget |
| `restore` hiányzó fájl | Rossz `--include` útvonal | Listázd a snapshot fájljait: `restic ls latest /srv/share` |

### <a id="f17-6-katasztrofa"></a>F17.6 Katasztrófa-visszaállítás új gépre (fájlszerver elvesztése) [FS]

Ez az eljárás **akkor kell**, ha a `fs01` nem használható, és a `/etc/restic/*.pass` fájlok is elvesztek. A jelszavak a **3. borítékból** kerülnek vissza.

```bash
# 1. Új gépen: restic telepítése, a USB csatolása, vagy az off-site repó elérése
sudo dnf install -y restic
sudo install -d -m 0700 /etc/restic

# 2. A 3. borítékból a jelszavak visszaírása (kézzel, nem másolással)
sudo install -m 0600 /dev/null /etc/restic/fs01.pass
sudo install -m 0600 /dev/null /etc/restic/fs01-offsite.pass
sudo nano /etc/restic/fs01.pass            # helyi repó jelszava (3. boríték)
sudo nano /etc/restic/fs01-offsite.pass    # off-site repó jelszava (3. boríték)

# 3. Off-site env visszaállítása a borítékban tárolt AWS-kulcsokkal
sudo tee /etc/restic/fs01-offsite.env <<'EOF'
RESTIC_REPOSITORY=s3:https://s3.szolgaltato.example/cegbackup/restic-fs01
AWS_ACCESS_KEY_ID=WORM_KULCS
AWS_SECRET_ACCESS_KEY=WORM_TITOK
EOF
sudo chmod 0600 /etc/restic/fs01-offsite.env

# 4. Visszaállítás az off-site repóból egy ideiglenes célba
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass snapshots'
sudo bash -c 'set -a; . /etc/restic/fs01-offsite.env; set +a; restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass restore latest --target /srv/restore'

# 5. Az adatok ellenőrzése, majd az éles mappába helyezése a vezetővel egyeztetve
```

> **Figyelem:** a `restore` a fájlok tulajdonosát és jogait is visszaállítja, de a kvóta-leképezéseket (`/etc/projid`, `/etc/projects`) és a `/etc/exports` fájlt **nem**. Ezeket az F9–F11 lépéseivel kell újra felépíteni.

### <a id="f17-7-ipa-restore"></a>F17.7 IPA-visszaállítás tesztgépen [IPA]

Az `ipa-restore` a teljes IPA-állapotot állítja vissza. **Soha ne futtasd éles `ipa01`-en próba nélkül.**

```bash
# 1. A titkosított archívum visszafejtése a 3. borítékból származó jelszóval
sudo install -m 0600 /dev/null /root/ipa-restore.pass
sudo bash -c 'read -rsp "IPA-mentési jelszó (3. boríték): " P; echo; printf "%s" "$P" > /root/ipa-restore.pass; unset P'
gpg --decrypt --batch --pinentry-mode loopback --passphrase-file /root/ipa-restore.pass \
  -o /root/ipa-backup.tar.gz /mnt/backup/ipa/ipa-backup-ÉÉÉÉ-HH-NN.tar.gz.gpg
sudo shred -u /root/ipa-restore.pass

# 2. Kicsomagolás és az ipa-restore futtatása tesztgépen
tar -xzf /root/ipa-backup.tar.gz -C /root/
sudo ipa-restore --data --online /root/ipa-full-*    # a pontos kapcsolók a verziótól függnek; tesztelj
```

> **Ellenőrzés:** a visszaállított tesztgépen `ipa user-find | wc -l` és `ipa hbacrule-find` adjon vissza az élesben lévő értékekkel egyező számot. Ha nem, ne állítsd élesbe, és nézd meg az `ipa-restore` naplóját.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f18-dokumentacio"></a>F18 – Dokumentáció, átadás, szeparált vészhelyzeti borítékok

### F18.1 Központi konfiguráció-repó (Single Source of Truth)

```text
infra-config/
├── CHANGELOG.md
├── ipa01/    # automount, sudorules, hbacrules exportok
└── fs01/     # exports, projid, projects, idmapd.conf, drive-provision.sh, fs01-backup.sh, fs01-offsite-sync.sh
```

### F18.2 Változtatási napló (`CHANGELOG.md`)

Minden módosításnál rögzítsd a dátumot, a végrehajtót és a jegyszámot (TICKET-xxx).

### <a id="f18-3-boritekok"></a>F18.3 Szeparált vészhelyzeti borítékok (és az operatív kulcsok különválasztása)

1. **1. boríték (`breakglass-adm`):** napi rendszergazdai kiesés esetén használt vészhelyzeti fiók jelszava.
2. **2. boríték (IPA `admin` + Directory Manager):** csak súlyos katasztrófa-helyreállításhoz.
3. **3. boríték (Katasztrófa-helyreállítási kulcsok):** az `fs01.pass` és `fs01-offsite.pass` jelszavak, az off-site WORM AWS-kulcsai, az IPA-mentés titkosító jelszava és a WORM/S3 admin fiók belépési adatai.

Mindegyik borítékot **Varga Eszter** őrzi (tartalék/széf-szabály: F0.2), minden nyitás naplózva van (ki, mikor, milyen okkal, az F0.2 szerinti SLA alapján), és utána az érintett jelszó **kötelezően** cserére kerül.

> **Operatív súrlódás elkerülése:** a napi/heti `restic` futtatáshoz és a rutinszerű fájlvisszaállításhoz **nem** kell kinyitni a 3. borítékot (a gép a root-only `/etc/restic/*.pass` fájlból dolgozik). A 3. borítékra **csak** teljes szervervesztéskor (F17.6), új gépre való visszaállításkor vagy az IPA-mentés titkosításakor (F17.4, F17.7) van szükség.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="9-forgato"></a>9. Üzemeltetési forgatókönyvek (S1–S6)

### S1 – Új munkatárs érkezik: Kertész Ádám (logisztika)
1. **[IPA]** Felhasználó létrehozása az F5.2 szerinti folyamattal (kezdőjelszó a `/root/onboarding/`-ba), `dolgozok` + `logisztika` csoporttagság.
2. **[IPA]** Ha új gép van, csatlakoztatás és `hg-workstations` tagság.
3. **[FS]** `drive-provision.sh` automatikusan fut éjjel 02:00-kor (sürgősen kézzel futtatható).
4. **[KLIENS]** Első belépés, kötelező jelszócsere, `cd /drive/$USER`.
5. **Kiosztás:** a kezdőjelszót személyesen adjátok át, majd `shred -u` a fájlon (max. 5 munkanap).

### S2 – Kilépő munkatárs: Horváth Zsolt
1. **[IPA]** `ipa user-disable horvath.zsolt` – még aznap.
2. **[IPA]** A már kiadott Kerberos-jegyek lejárnak; sürgős esetben a gépeken `kdestroy`-jal törölhetők.
3. **[FS]** **HR / vezetői jóváhagyás után** a munkafájlok átadása Kertész Ádámnak (`chown`), személyes adatok GDPR-szerinti elkülönítésével.
4. **[FS]** `xfs_quota -x -c 'limit -p bhard=0 drive-horvath.zsolt' /srv/share`.
5. **[FS]** `restic` mentés futtatása (a kilépés pillanatáig tartó állapot megőrzése), majd 30 nap után végleges archiválás/törlés az élő rendszeren. A WORM-retenció alatt a törlés a mentéstárban nem lehetséges, ezért a GDPR-megőrzési kivételt és a jogi indokot írásban kell rögzíteni.

### S3 – Kvóta betelt: Szabó Márk
1. **[FS]** `sudo xfs_quota -x -c 'report -p -h' /srv/share | grep drive-szabo`.
2. **[FS]** Nagy fájlok listázása (`du -ah ... | sort -rh | head -20`).
3. **[KLIENS]** Takarítás / áthelyezés a `/projects`-be.
4. **[FS]** Indokolt esetben kvótaemelés (`xfs_quota -x -c 'limit -p bhard=20g drive-szabo.mark' /srv/share`).

### S4 – Csoportváltás: Papp Lilla (ügyfélszolgálat → értékesítés)
1. **[IPA]** `ipa group-remove-member ugyfelszolgalat --users=papp.lilla` és `ipa group-add-member ertekesites --users=papp.lilla`.
2. **[KLIENS]** `sudo sss_cache -E`, majd `id papp.lilla` ellenőrzés.
3. **[FS]** A jogosultság automatikusan frissül; a korábbi mappában maradó fájlokról a vezető dönt.

### S5 – Vészhelyzet: Nagy Anna nem elérhető
1. **Varga Eszter** (vagy a tartalék-őrző / széf-szabály szerint) az F0.2 SLA szerint kinyitja az **1. borítékot** (`breakglass-adm`) és átadja a **kijelölt technikai helyettesnek / MSP-nek**. A nyitást naplózza.
2. **[IPA]** `ipa user-enable breakglass-adm`.
3. **[FS]/[IPA]** Sürgős művelet elvégzése, a lehető legkisebb hatókörben.
4. **[IPA]** `ipa user-disable breakglass-adm` – **azonnal**.
5. **[IPA]** Jelszócsere, új 1. boríték, a nyitás naplózása.

Ha a vészhelyzet fájlszerver-adatot érint (pl. zsarolóvírus), **ne** futtass `restic`-mentést a fertőzött állapotról a régi snapshotok felülírásának elkerülésére. Előbb válaszd szét a hálózatot, és az F17.6 szerint állíts vissza.

### S6 – Negyedéves felülvizsgálat
1. **[IPA]** `admins` csoport, `sudo-admin-full`, HBAC-szabályok és letiltott fiókok ellenőrzése.
2. **[FS]** XFS kvóták, **helyi ÉS off-site `restic` visszaállítási próba** (F17.5), a WORM-tárhely mérete, a havi költség és a GDPR-retenciós nyilvántartás ellenőrzése.
3. **[IPA]** IPA-mentés visszaállítása tesztgépen (F17.7).
4. **Szervezet:** a 3 boríték épsége, a tartalék-őrző/széf elérhetősége, a technikai helyettes/MSP elérhetősége és a vészhelyzeti SLA betartásának ellenőrzése.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="10-tanulsagok"></a>10. Tanulságok összefoglalása

| Tanulság | Honnan jön | Mit tegyél |
|---|---|---|
| A boríték-őrző ≠ technikai helyettes | F0.2 | Jelölj ki tesztelt helyettest vagy MSP-t SLA-val, plusz tartalék-őrzőt |
| Napi fiók ≠ admin fiók | F5.1 | `nagy.anna` nincs az `admins`-ban |
| A `--random` jelszó egyszer látszik | F5 | Azonnal root-only fájlba, kiosztás és `shred` |
| A cron nem interaktív | F13 | Használj keytabos `kinit -k`-t, fix FQDN-t és `trap cleanup`-ot |
| A `sudo` külön szolgáltatás a HBAC-ban | F16 | Engedd a `sudo` PAM-szolgáltatást is, és teszteld |
| A `--delete` nem véd zsarolóvírus ellen | F17 | Verziózott, titkosított, off-site WORM `restic` mentés |
| A partícionálás visszafordíthatatlan | F9 | Ellenőrzés először, megerősítés, csak utána `mklabel` |
| A mentés csak akkor ér valamit, ha visszaállítható | F17.6, F17.7 | Próbáld ki a visszaállítást új gépen, a jelszavak a borítékból jönnek |
| Egy hiányzó mountpoint ne okozzon csendes hibát | F17.2 | `mountpoint -q` ellenőrzés a szkriptek elején |
| Ne egy borítékban legyen minden kulcs | F18.3 | 3 külön boríték, naplózott nyitással |

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="11-checklist"></a>11. Összesítő ellenőrzőlista (első éles napig)

- [ ] F0 kész: tervezés, helyettes/MSP (SLA), tartalék boríték-őrző, WORM off-site cél retenciós idővel, GDPR-indoklással és költségkerettel, valós domain
- [ ] F1 kész: hosztnév, IP, DNS, `chrony` (ipa01: külső forrás, kliensek: ipa01)
- [ ] F2–F3 kész: `ipa-healthcheck` tiszta, jelszópolitika, `breakglass-adm` letiltva
- [ ] F4–F5 kész: POSIX csoportok, 13 IPA fiók, `nagy.anna` nincs `admins`-ban, kezdőjelszavak kiosztva és `shred`-elve (5 munkanapon belül)
- [ ] F6–F8 kész: `fs01` service-keytab (`service-add-host`, `kinit admin` után), **10** munkaállomás csatlakozott és hostgroup-ban van
- [ ] F9–F11 kész: XFS `prjquota` (megerősített partícionálás, idempotens `/etc/projid`), jogok és sticky bit, NFSv4 `crossmnt`, tűzfal (`nfs`), SELinux, `rpc-gssd`
- [ ] F12–F14 kész: automount (wildcard-korlát ismert), `drive-provision.sh` (explicit `uid:gid`, `300000+uid` ütközésvizsgálat, mountpoint-ellenőrzés) + cron, kliens-tesztek
- [ ] F15–F16 kész: sudo, HBAC tesztek zöldek (incl. `sudo` service és `breakglass-adm` tiltás), `allow_all` tiltva, valós belépési teszt sikeres
- [ ] F17 kész: `restic` napi mentés (USB-ellenőrzéssel) + heti `check` + off-site WORM szinkron explicit kapcsolókkal + korlátozott `backupcopy` + IPA-mentés `scp`-vel fs01-re + hibakeresési mátrix
- [ ] F17.6 és F17.7 **kipróbálva** tesztgépen (visszaállítás a 3. borítékból)
- [ ] F18 kész: központi Git-repó, 3 szeparált boríték, a borítékok tartalma és az őrzés naplózva

---

*Ez a tananyag élő dokumentum. Ha változik a cég, a dolgozók vagy a gépek, a táblázatokat frissítsd, és növeld a verziószámot.*