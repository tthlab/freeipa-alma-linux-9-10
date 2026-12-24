# FreeIPA + fájlszerver – gyakorlati tananyag nulláról (v4.2)

> **Változásnapló v4.2 (2026-12-24)**
> - F5: a kezdőjelszavak kezelése biztonságos kiosztási folyamattal (korábban elvesztek).
> - F6: a `nfs/fs01` service-keytab lekéréséhez a host jogosultsága explicit megadva.
> - F9: fstab-bejegyzés és `mkfs` idempotens, védelemmel az adatvesztés ellen.
> - F11: `sec=krb5p` kliens- és szerveroldali előfeltételei (`rpc-gssd`, tűzfal, SELinux).
> - F12: wildcard-automount korlátainak dokumentálása.
> - F13: előfeltétel (F14) egyértelműen jelölve.
> - F14: a keytab-stratégia egységesítve (host principal, tudatos kockázatvállalással).
> - F16: a `sudo` PAM-szolgáltatás HBAC-szabálya és tesztjei hozzáadva.
> - F17: a `restic` környezeti változói és futtatása root alatt működőképes; az ütemezés és a külső tárolási elkülönítés leírva.
> - Időszinkron: az `ipa01` külső forrást kap.

> **Kinek szól:** kollégáknak, akik a v1–v3 kisokönyvek alapján most végig akarják csinálni a teljes rendszert egy kis cégben.
> **Mit tanulsz:** a rendszer felépítését időbeli sorrendben: a tervezéstől a napi üzemeltetésig.
> **Verzió:** 4.2 · **Dátum:** 2026-12-24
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
- [F13 – Kliens-tesztek](#f13-kliens-teszt)
- [F14 – Mappa-automatizálás (keytab + cron)](#f14-cron)
- [F15 – Sudo-szabályok](#f15-sudo)
- [F16 – HBAC-szabályok, `allow_all` tiltása](#f16-hbac)
- [F17 – Mentés és visszaállítási próba (verziózott + titkosított + off-site)](#f17-mentes)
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
| `fs01.example.com` | Fájlszerver | 192.168.10.20 | `/drive`, `/projects`, `/iroda` |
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
| F0 | Tervezés, döntések, helyettes/MSP | papíron | 1–2 óra |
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
| F13 | Kliens-tesztek (F14 után) | [KLIENS] + [FS] | 1 óra |
| F14 | Mappa-automatizálás (keytab + cron) | [FS] | 1 óra |
| F15 | Sudo-szabályok | [IPA] | 1 óra |
| F16 | HBAC-szabályok, `allow_all` tiltása | [IPA] | 1 óra |
| F17 | Mentés és visszaállítási próba | [FS] + [IPA] | 2 óra |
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
| Mentés | **Verziózott + titkosított + off-site (3-2-1 elv)** | Zsarolóvírus/tűz/lopás elleni védelem |
| Naplózás | Központi, admin által nem törölhető napló-továbbítás (későbbi bővítés: rsyslog/Loki) | Auditálhatóság |
| Időforrás | `ipa01` külső NTP-forrással (vagy a router NTP-jével) | Kerberos-stabilitás |

### F0.2 Az egyetlen rendszergazda problémája

1. A **boríték őrzője** (Varga Eszter, pénzügyi vezető) biztosítja a *szegregációt* (a kulcs nincs az igazgatónál).
2. A **műszaki helyettes** (kijelölt külső MSP vagy belső IT-partner) biztosítja az *üzletmenetet* (van, aki ténylegesen tudja használni a kulcsot).
3. A borítékokat **szétválasztva** kezeljük (lásd [F18.3](#f18-3-boritekok)), hogy ne egyetlen boríték nyitásával kerüljön ki minden rendszerkulcs.

### F0.3 Ellenőrző lista (F0 végére)

- [ ] Gépek IP-címei kiosztva (0.2)
- [ ] Dolgozók listája és csoportjai (0.1)
- [ ] Kvótatervezés kész (0.3)
- [ ] Boríték-őrző **és** technikai helyettes/MSP kijelölve
- [ ] Off-site titkosított mentési cél kijelölve (pl. külső S3/Backblaze vagy másik telephelyi NAS)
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

A parancs két jelszót kér (mindkettő **külön** borítékba kerül!):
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

> **Titokkezelési szabály:** a `--random` jelszót a parancs **egyszer** írja ki. Azonnal írd a 1. borítékba tett lapra, majd töröld a képernyőt (`clear`). Ne hagyd a terminál-scrollbackben, ne másold chatbe/e-mailbe.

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

> **Kezdőjelszavak szabálya:** az `ipa user-add --random` a jelszót **egyszer** írja ki. Ezért minden létrehozott felhasználónál a jelszót azonnal egy root-only fájlba mentjük (`/root/onboarding/`, 0600), majd személyesen vagy zárt borítékban adjuk át, és a fájlt a kiosztás után **biztonságosan töröljük** (`shred -u`). Az IPA admin által beállított jelszó alapértelmezetten **első belépéskor kötelezően cserélendő**; ezt ellenőrizd az első belépési tesztnél.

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

Készítsd el a `users.csv` fájlt az admin munkaállomáson:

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

Idempotens feldolgozás (újrafuttatható, nem akad meg, ha egy felhasználó vagy tagság már létezik). A kezdőjelszavak a `/root/onboarding/` könyvtárba kerülnek:

```bash
set -euo pipefail
tail -n +2 users.csv | while IFS=, read -r login ker vez email csop; do
  if ipa user-show "$login" >/dev/null 2>&1; then
    echo "[SKIP] Már létezik: $login (jelszó nem íródik újra)"
  else
    echo "[ADD] Létrehozás: $login"
    pw=$(ipa user-add "$login" --first="$ker" --last="$vez" --email="$email" \
      --shell=/bin/bash --random | awk -F': *' '/Random password/{print $2}')
    [[ -n "$pw" ]] || { echo "[HIBA] Nincs jelszó: $login"; exit 1; }
    printf '%s\n' "$pw" > "/root/onboarding/$login.txt"
    chmod 600 "/root/onboarding/$login.txt"
  fi
  for g in ${csop//;/ }; do
    ipa group-add-member "$g" --users="$login" || echo "[FIGYELEM] Tagság nem állítható be: $g / $login"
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
# [FS]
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

# [FS] – a keytab lekérése csak akkor sikerül, ha a service-add-host megtörtént
sudo ipa-getkeytab -s ipa01.example.com \
  -p nfs/fs01.example.com -k /etc/krb5.keytab
sudo klist -k /etc/krb5.keytab | grep nfs
```

> **Hibaelhárítás:** ha az `ipa-getkeytab` „Insufficient access” hibát ad, ellenőrizd az `ipa service-show nfs/fs01.example.com` kimenetében a `Managed by` sorát (várt: `fs01.example.com`).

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

> **Adatvédelmi figyelmeztetés:** az `mkfs.xfs` minden korábbi adatot töröl. Az alábbi parancs csak akkor formáz, ha a partíción **nincs** már fájlrendszer.

```bash
sudo parted /dev/sdb --script mklabel gpt mkpart primary xfs 0% 100%

if sudo blkid -s TYPE -o value /dev/sdb1 | grep -q xfs; then
  echo "[FIGYELEM] /dev/sdb1 már XFS – formázás kihagyva"
else
  sudo mkfs.xfs /dev/sdb1
fi

sudo mkdir -p /srv/share

UUID=$(sudo blkid -s UUID -o value /dev/sdb1)
grep -q "UUID=$UUID " /etc/fstab || echo "UUID=$UUID /srv/share xfs defaults,prjquota 0 0" | sudo tee -a /etc/fstab
sudo mount -a
mount | grep /srv/share
```

`/etc/projid` és `/etc/projects` (a `tee` a teljes fájlt felülírja, ezért újrafuttatható):

```bash
sudo tee /etc/projid <<'EOF'
projects:900
iroda-penzugy:202001
iroda-ertekesites:202002
iroda-marketing:202003
iroda-ugyfelszolgalat:202004
iroda-logisztika:202005
iroda-vezetoseg:202006
EOF

sudo tee /etc/projects <<'EOF'
900:/srv/share/projects
202001:/srv/share/iroda/penzugy
202002:/srv/share/iroda/ertekesites
202003:/srv/share/iroda/marketing
202004:/srv/share/iroda/ugyfelszolgalat
202005:/srv/share/iroda/logisztika
202006:/srv/share/iroda/vezetoseg
EOF
```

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

> **Miért fontos a `crossmnt` és az explicit almegosztás:** így az NFSv4 `fsid=0` gyökér alatt a `fs01.example.com:/projects`, `:/drive/<user>` és `:/iroda/<csoport>` útvonalak disztribúciótól függetlenül, stabilan csatolódnak.

### F11.2 Tűzfal és SELinux [FS]

Az NFSv4 mellett a `mountd` és az `rpc-bind` is szükséges a tanúsítványos (`krb5p`) csatlakozáshoz:

```bash
sudo firewall-cmd --permanent --add-service={nfs,mountd,rpc-bind}
sudo firewall-cmd --reload

# SELinux: az export-könyvtárak kontextusa és a boolean
sudo semanage fcontext -a -t public_content_rw_t "/srv/share(/.*)?" 2>/dev/null || \
  sudo semanage fcontext -m -t public_content_rw_t "/srv/share(/.*)?"
sudo restorecon -Rv /srv/share >/dev/null
sudo setsebool -P nfs_export_all_rw on
sudo ausearch -m avc -ts recent | tail -n 5   # Ha van friss AVC-hiba, ezt vizsgáld ki
```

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

A `sec=krb5p` csatlakozáshoz a kliensnek kell a Kerberos-jegy-kezelő (`rpc-gssd`) és a gépi keytab (az `ipa-client-install` már létrehozta):

```bash
sudo dnf install -y nfs-utils
sudo systemctl enable --now rpc-gssd nfs-idmapd
sudo klist -k /etc/krb5.keytab | grep host/   # Gépi kulcs megléte
```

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

> **Ismert korlát (wildcard-térkép):** a `*` kulcs miatt az `ls /drive` és az `ls /iroda` **üres listát** mutat, mert az automount csak a ténylegesen kért nevet csatolja. Ez normális viselkedés, nem hiba. A felhasználók a saját `/drive/$USER`-t, a csoporttagok a `/iroda/<csoport>` mappát érik el közvetlenül (a jogosultságot a fájlrendszer érvényesíti). Ezt a munkatársaknak a bevezetésnél el kell mondani.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f13-kliens-teszt"></a>F13 – Kliens-tesztek

**Hol:** **[KLIENS]** és **[FS]**

> **Előfeltétel:** az [F14.3](#f14-3-futtatas) `drive-provision.sh` futtatása már lefutott, különben a `/drive/<login>` mappák nem léteznek. Ez a fázis tehát az F14 után végezhető el, a számozás a tananyag belső sorrendjét nem változtatja.

Teszteld pozitív és negatív irányban:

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

## <a id="f14-cron"></a>F14 – Mappa-automatizálás (keytab + cron)

**Hol:** **[FS]**

A `cron` nem rendelkezik interaktív Kerberos-jeggyel. A szkript ezért a fájlszerver **host principal** kulcsával kér jegyet (`host/fs01.example.com`).

> **Tudatos döntés és kockázat:** a host-kulcs a root számára olvasható `/etc/krb5.keytab`-ban van. Ezzel a szkript a felhasználólistát olvassa az IPA-ból (a hitelesített principalok alapértelmezetten olvashatják a felhasználói adatokat), de nem módosít. Ha a fájlszerver root-jogosultsága kompromittálódik, a host-kulcs is kiszivárog, ezért a fájlszerver hozzáférés-védelme (SSH-kulcs, MFA a rendszergazdai belépéshez, frissítések) kiemelten fontos. A dedikált service principal bevezetése a következő iterációban megfontolandó.

### F14.1 Keytab ellenőrzés

```bash
# [FS]
sudo klist -k /etc/krb5.keytab | grep host/fs01.example.com
```

### F14.2 A nem-interaktív szkript (`/usr/local/sbin/drive-provision.sh`) [FS]

```bash
#!/usr/bin/env bash
# drive-provision.sh – /drive mappa és 15 GB kvóta az IPA-felhasználókhoz
set -euo pipefail

BASE=/srv/share/drive
MOUNT=/srv/share
QUOTA=15g
DRY=${1:-}
KRB5CCNAME=/tmp/krb5cc_drive_provision

export KRB5CCNAME
cleanup() { kdestroy -c "$KRB5CCNAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

# Nem-interaktív hitelesítés a fájlszerver host keytabjával
kinit -k -t /etc/krb5.keytab "host/$(hostname -f)"

ipa user-find --sizelimit=0 --raw \
  | awk -F': ' '/^  uid:/{u=$2} /^  uidnumber:/{print u, $2}' \
  | while read -r login uid; do
      # Admin és vészhelyzeti fiókoknak nem kell /drive
      [[ "$login" == "admin" || "$login" == *-adm ]] && continue

      dir="$BASE/$login"
      pid=$((100000 + uid))
      name="drive-$login"

      [[ -d "$dir" ]] && continue

      echo "Új /drive mappa: $login (uid $uid, projekt $pid)"
      [[ "$DRY" == "--dry-run" ]] && continue

      mkdir -p "$dir"
      chown "$uid:$uid" "$dir"
      chmod 0700 "$dir"

      grep -q "^$name:" /etc/projid   || echo "$name:$pid" >> /etc/projid
      grep -q "^$pid:"  /etc/projects || echo "$pid:$dir"  >> /etc/projects

      xfs_quota -x -c "project -s $name" "$MOUNT"
      xfs_quota -x -c "limit -p bhard=$QUOTA $name" "$MOUNT"
    done
```

### <a id="f14-3-futtatas"></a>F14.3 Telepítés és futtatás [FS]

```bash
sudo chmod 0750 /usr/local/sbin/drive-provision.sh
sudo /usr/local/sbin/drive-provision.sh --dry-run
sudo /usr/local/sbin/drive-provision.sh
echo '0 2 * * * root /usr/local/sbin/drive-provision.sh >> /var/log/drive-provision.log 2>&1' \
  | sudo tee /etc/cron.d/drive-provision
```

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

> **Fontos:** a `sudo` külön PAM-szolgáltatás. Ha a HBAC-szabály nem engedi a `sudo` szolgáltatást, az admin a helyes jelszóval is „Permission denied” hibát kap, az `allow_all` tiltása után.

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

# Csak ha mindhárom fenti csoport minden tesztje rendben van:
ipa hbacrule-disable allow_all
```

Az `hbactest` csak a HBAC-szabályt ellenőrzi. Az `allow_all` tiltása után **a valós belépést is** próbáld ki: egy admin fiókkal `sudo -l` a fájlszerveren, és egy dolgozói fiókkal sikertelen SSH a fájlszerverre.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f17-mentes"></a>F17 – Mentés és visszaállítási próba (verziózott + titkosított + off-site)

**Hol:** **[FS]** és **[IPA]**

> **Miért nem elég az `rsync --delete` USB-re:** zsarolóvírus vagy véletlen törlés esetén a `--delete` törli a jó mentést is, a titkosítatlan USB pedig fizikai lopás/tűz esetén GDPR-incidens.

### F17.1 Fájlok mentése: `restic` (titkosított, verziózott, off-site) [FS]

A környezeti változókat fájlba tesszük, így a `sudo` és a `cron` is ugyanazokat használja:

```bash
sudo dnf install -y restic
sudo install -d -m 0700 /etc/restic

sudo tee /etc/restic/fs01.env <<'EOF'
RESTIC_REPOSITORY=/mnt/backup/restic-fs01   # helyi, LUKS-titkosított USB
# Off-site cél (másodlagos repo): RESTIC_REPOSITORY=s3:https://...
RESTIC_PASSWORD_FILE=/etc/restic/fs01.pass
EOF
sudo chmod 0600 /etc/restic/fs01.env
```

A jelszófájlt **ne** csak erre a gépre tárold: másolatot a 3. borítékba kerül. Az inicializálás egyszer:

```bash
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic init'
```

Napi mentés és megőrzési szabály (cron, 03:00, az F14 02:00-s futása után):

```bash
sudo tee /usr/local/sbin/fs01-backup.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
set -a; . /etc/restic/fs01.env; set +a
restic backup /srv/share
restic forget --keep-daily 14 --keep-weekly 8 --keep-monthly 6 --prune
restic check --read-data-subset=1/20   # heti ellenőrzés-mintavétel (naponta 1/20 rész)
EOF
sudo chmod 0750 /usr/local/sbin/fs01-backup.sh
echo '0 3 * * * root /usr/local/sbin/fs01-backup.sh >> /var/log/fs01-backup.log 2>&1' \
  | sudo tee /etc/cron.d/fs01-backup
```

Az off-site másolatot **legalább heti egyszer** szinkronizáld egy második `restic` repóba (pl. titkosított S3 vagy másik telephely). Ransomware-védelemhez érdemes olyan tárolót választani, ahol a kliens **csak írhat és nem törölhet** (pl. `rest-server --append-only`).

### F17.2 IPA-mentés [IPA]

```bash
sudo ipa-backup
# A kimenet NEM titkosított. Titkosítsd és vidd off-site tárhelyre:
sudo tar -C /var/lib/ipa -czf - backup | \
  gpg --symmetric --cipher-algo AES256 --batch --passphrase-file /etc/restic/ipa-backup.pass \
  -o /mnt/backup/ipa-backup-$(date +%F).tar.gz.gpg
```

### F17.3 Visszaállítási próba [FS]

Havonta legalább egyszer állíts vissza egy tesztfájlt a `restic` repóból ideiglenes helyre:

```bash
sudo bash -c 'set -a; . /etc/restic/fs01.env; set +a; restic restore latest --target /tmp/restore-test --include /srv/share/projects/teszt.txt'
```

Az IPA-mentés visszaállítását (`ipa-restore`) **nem élesen**, hanem tesztgépen gyakorold, negyedévente.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f18-dokumentacio"></a>F18 – Dokumentáció, átadás, szeparált vészhelyzeti borítékok

### F18.1 Központi konfiguráció-repó (Single Source of Truth)

A konfigurációk exportját **egyetlen központi Git-repóban** (pl. privát belső Git vagy `ipa01` + `fs01` almappákban) tartsd:

```text
infra-config/
├── CHANGELOG.md
├── ipa01/    # automount, sudorules, hbacrules exportok
└── fs01/     # exports, projid, projects, idmapd.conf, drive-provision.sh, fs01-backup.sh
```

### F18.2 Változtatási napló (`CHANGELOG.md`)

Minden módosításnál rögzítsd a dátumot, a végrehajtót és a jegyszámot (TICKET-xxx).

### <a id="f18-3-boritekok"></a>F18.3 Szeparált vészhelyzeti borítékok

**Ne** tegyél minden rendszerkulcsot egyetlen borítékba:

1. **1. boríték (`breakglass-adm`):** napi rendszergazdai kiesés esetén használt vészhelyzeti fiók jelszava.
2. **2. boríték (IPA `admin` + Directory Manager):** csak súlyos katasztrófa-helyreállításhoz.
3. **3. boríték (`restic` / LUKS / IPA-mentés titkosítási kulcsok):** adat-visszaállításhoz.

Mindegyik borítékot **Varga Eszter** őrzi, minden nyitás naplózva van, és utána az érintett jelszó **kötelezően** cserére kerül.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="9-forgato"></a>9. Üzemeltetési forgatókönyvek (S1–S6)

### S1 – Új munkatárs érkezik: Kertész Ádám (logisztika)
1. **[IPA]** Felhasználó létrehozása az F5.2 szerinti folyamattal (kezdőjelszó a `/root/onboarding/`-ba), `dolgozok` + `logisztika` csoporttagság.
2. **[IPA]** Ha új gép van, csatlakoztatás és `hg-workstations` tagság.
3. **[FS]** `drive-provision.sh` automatikusan fut éjjel 02:00-kor (sürgősen kézzel futtatható).
4. **[KLIENS]** Első belépés, kötelező jelszócsere, `cd /drive/$USER`.
5. **Kiosztás:** a kezdőjelszót személyesen adjátok át, majd `shred -u` a fájlon.

### S2 – Kilépő munkatárs: Horváth Zsolt
1. **[IPA]** `ipa user-disable horvath.zsolt` – még aznap.
2. **[IPA]** A már kiadott Kerberos-jegyek lejárnak (alapértelmezetten legfeljebb néhány órán belül); sürgős esetben a host-szintű jegyek `kdestroy`-jal a gépeken törölhetők.
3. **[FS]** **HR / vezetői jóváhagyás után** a munkafájlok átadása Kertész Ádámnak (`chown`), személyes adatok GDPR-szerinti elkülönítésével.
4. **[FS]** `xfs_quota -x -c 'limit -p bhard=0 drive-horvath.zsolt' /srv/share`.
5. **[FS]** Verziózott mentés futtatása, majd 30 nap után végleges archiválás/törlés.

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
1. **Varga Eszter** kinyitja az **1. borítékot** (`breakglass-adm`) és átadja a **kijelölt technikai helyettesnek / MSP-nek**.
2. **[IPA]** `ipa user-enable breakglass-adm`.
3. **[FS]/[IPA]** Sürgős művelet elvégzése.
4. **[IPA]** `ipa user-disable breakglass-adm` – **azonnal**.
5. **[IPA]** Jelszócsere, új 1. boríték, a nyitás naplózása.

### S6 – Negyedéves felülvizsgálat
1. **[IPA]** `admins` csoport, `sudo-admin-full`, HBAC-szabályok és letiltott fiókok ellenőrzése.
2. **[FS]** XFS kvóták és **tényleges `restic` visszaállítási próba**.
3. **[IPA]** IPA-mentés visszaállítása tesztgépen.
4. **Szervezet:** a 3 boríték épségének és a technikai helyettes/MSP elérhetőségének ellenőrzése.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="10-tanulsagok"></a>10. Tanulságok összefoglalása

| Tanulság | Honnan jön | Mit tegyél |
|---|---|---|
| A boríték-őrző ≠ technikai helyettes | F0.2 | Jelölj ki tesztelt helyettest vagy MSP-t |
| Napi fiók ≠ admin fiók | F5.1 | `nagy.anna` nincs az `admins`-ban |
| A `--random` jelszó egyszer látszik | F5 | Azonnal root-only fájlba, majd kiosztás és `shred` |
| A cron nem interaktív | F14 | Használj keytabos `kinit -k`-t és `trap cleanup`-ot |
| A `sudo` külön szolgáltatás a HBAC-ban | F16 | Engedd a `sudo` PAM-szolgáltatást is, és teszteld |
| A `--delete` nem véd zsarolóvírus ellen | F17 | Verziózott, titkosított, off-site mentés (`restic`) |
| Ne egy borítékban legyen minden kulcs | F18.3 | 3 külön boríték, naplózott nyitással |

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="11-checklist"></a>11. Összesítő ellenőrzőlista (első éles napig)

- [ ] F0 kész: tervezés, helyettes/MSP, off-site mentési cél, valós domain
- [ ] F1 kész: hosztnév, IP, DNS, `chrony` (ipa01: külső forrás, kliensek: ipa01)
- [ ] F2–F3 kész: `ipa-healthcheck` tiszta, jelszópolitika, `breakglass-adm` letiltva
- [ ] F4–F5 kész: POSIX csoportok, 13 IPA fiók, `nagy.anna` nincs `admins`-ban, kezdőjelszavak kiosztva és `shred`-elve
- [ ] F6–F8 kész: `fs01` service-keytab (`service-add-host`), **10** munkaállomás csatlakozott és hostgroup-ban van
- [ ] F9–F11 kész: XFS `prjquota`, jogok, NFSv4 `crossmnt`, tűzfal (`mountd`, `rpc-bind`), SELinux ellenőrizve, kliens `rpc-gssd`
- [ ] F12–F14 kész: automount (wildcard-korlát ismert), keytabos `drive-provision.sh` + cron, pozitív/negatív tesztek
- [ ] F15–F16 kész: sudo, HBAC tesztek zöldek (incl. `sudo` service), `allow_all` tiltva, valós belépési teszt sikeres
- [ ] F17–F18 kész: `restic` env + cron, off-site másolat, visszaállítási próba, IPA-mentés titkosítva, központi Git-repó, 3 külön boríték

---

*Ez a tananyag élő dokumentum. Ha változik a cég, a dolgozók vagy a gépek, a táblázatokat frissítsd, és növeld a verziószámot.*
