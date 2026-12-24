# FreeIPA + fájlszerver – gyakorlati tananyag nulláról (v4.20)

> **Változásnapló v4.20 (2026-12-24)**
> - **Biztonságos előellenőrzés:** OS-, jogosultság-, DNS-, idő-, csomag-, mount- és lemezállapot ellenőrzése a módosító műveletek előtt.
> - **Idempotencia:** meglévő FreeIPA objektumok és fájlrendszer-elemek ellenőrzése; létező objektumot nem hozunk létre újra és nem tekintünk automatikusan helyesnek.
> - **F9:** a lemez azonosítása modell/sorozatszám/kapacitás/UUID alapján; automatikus `/dev/sdb` formázás megszüntetve; mentés és explicit jóváhagyás szükséges.
> - **F11:** függőségek telepítése a szolgáltatások indítása előtt; SELinux csomag és célzottabb konfiguráció; export- és Kerberos-ellenőrzés.
> - **F13:** zárolás, ellenőrzőpontok, meglévő home könyvtárak validálása, projektkvóta-regiszter konzisztencia és hibánál megállás.
> - **F17:** adatmount ellenőrzése, `flock`, `pipefail`, `.part` + hash + atomikus átadás, forrásadat csak igazolt célpéldány után törölhető.
> - **Mentés/DR:** XFS projektkvóta-konfiguráció külön mentése; helyreállítási célok, tesztelési eljárás és bizonyítékok bevezetése.
> - **Monitoring:** naplógrep helyett feladatfutás-, frissesség-, exit code- és riasztásellenőrzés; logrotate és központi naplózás előírása.
> - **Üzemeltetés:** egységes run ID / lépésnapló, change management, RACI, employee lifecycle és negyedéves DR-próba.

> **Kinek szól:** kollégáknak, akik a v1–v3 kisokönyvek alapján most végig akarják csinálni a teljes rendszert egy kis cégben.
> **Mit tanulsz:** a rendszer felépítését időbeli sorrendben: a tervezéstől a napi üzemeltetésig.
> **Verzió:** 4.20 · **Dátum:** 2026-12-24
> **Támogatott OS-platform (példa):** RHEL 9 / Rocky Linux 9 / AlmaLinux 9 (a parancsok `dnf`-re és `systemd`-re épülnek; élesítés előtt tesztkörnyezetben ellenőrizd!).
> **Megjegyzés a költség–haszonról (TCO):** 10 fős cégnél a saját FreeIPA + Kerberos NFSv4 + XFS kvóta magas üzemeltetési fegyelmet igényel. Csak akkor válaszd, ha van belső Linux-kompetencia **vagy** külső rendszergazdai (MSP) támogatási szerződés.
>
> **Fontos:** a dokumentum oktatási és mintakörnyezethez készült. A parancsokat az adott disztribúció és FreeIPA-verzió dokumentációjával, izolált tesztkörnyezetben validálni kell. A v4.20 nem helyettesíti a változás-jóváhagyást és a visszaállítási próbát.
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
- [F17 – Mentés, off-site, visszaállítási próba, monitoring (`restic`)](#f17-mentes)
- [F18 – Dokumentáció, átadás, szeparált vészhelyzeti borítékok](#f18-dokumentacio)
- [F19 – Üzemeltetési forgatókönyvek (S1–S6)](#9-forgato)
- [F20 – Tanulságok összefoglalása](#10-tanulsagok)
- [F21 – Összesítő ellenőrzőlista](#11-checklist)
- [F22 – Katasztrófa-helyreállítási terv (DR)](#f22-dr)
- [F23 – Üzemeltetési kontrollok és elfogadási kritériumok](#f23-kontrollok)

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

**Lemez:** 1 TB tervezett adatkapacitás. A `/dev/sdb` csak példa, soha nem tekinthető állandó eszközazonosítónak. A tényleges lemezt modell, sorozatszám, méret és UUID alapján kell azonosítani.

**Mértékegység:** a táblázat GB értékei decimálisak. A Linux-eszközök egy része GiB-t mutat; a kapacitástervezésben és a kvótákban egyetlen mértékegységet kell rögzíteni. A példában a `g` suffix eszközspecifikus értelmezését a telepített `xfs_quota` verzióval ellenőrizd.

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
| F17 | Mentés, off-site, visszaállítás, monitoring (`restic`) | [FS] + [IPA] | 3–4 óra |
| F18 | Dokumentáció, git, borítékok | minden | 1 óra |

Utána: **[F19 – Üzemeltetési forgatókönyvek (S1–S6)](#9-forgato)**.

---

## F-1 – Végrehajtási előfeltételek és biztonsági kapuk

**Cél:** minden destruktív vagy jogosultságot érintő művelet előtt legyen egyértelmű célgép, változtatási terv, mentés és visszaállási lehetőség.

### F-1.1 Támogatott környezet

- A parancsok `dnf`, `firewalld`, `systemd`, FreeIPA kliens/szerver és SELinux alapú RHEL 9 kompatibilis rendszercsaládra készültek.
- Debian/Ubuntu parancsokkal nem helyettesíthetők mechanikusan.
- Jegyezd fel: disztribúció, minor verzió, kernel, FreeIPA verzió, XFS és `restic` verzió.

```bash
cat /etc/os-release
uname -r
ipa --version 2>/dev/null || true
restic version 2>/dev/null || true
getenforce
```

### F-1.2 Kötelező biztonsági kapuk

1. Változtatási jegy: cél, felelős, jóváhagyó, időablak, kockázat, visszaállási terv.
2. Előzetes mentés: az érintett konfigurációs fájlokról és adatokról ellenőrzött mentés.
3. Tesztkörnyezet: első futtatás VM-pillanatképen vagy izolált laborban.
4. Destruktív művelet: két személyes ellenőrzés, pontos eszközazonosító és külön jóváhagyás.
5. Minden fázis végén post-check. Hiba esetén azonnali leállás; nem szabad a következő fázisra továbblépni.

### F-1.3 Egységes naplózási minta

A módosító szkriptek használjanak legalább `set -Eeuo pipefail`, `umask 077`, időbélyeget, futásazonosítót és lépésazonosítót. Például:

```bash
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)-$$"
LOG="/var/log/provision-${RUN_ID}.log"
exec > >(tee -a "$LOG") 2>&1
trap 'rc=$?; printf "[%s] run=%s status=FAILED exit=%s line=%s\n" "$(date -Is)" "$RUN_ID" "$rc" "${LINENO:-?}" >&2; exit "$rc"' ERR
log() { printf '[%s] run=%s %s\n' "$(date -Is)" "$RUN_ID" "$*"; }
log "START phase=preflight"
```

A napló titkokat, jelszavakat, keytab tartalmat és tokeneket nem tartalmazhat. A `set -x` éles környezetben tilos.

[↑ Tartalomjegyzék](#tartalomjegyzek)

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
| Naplózás | Központi, admin által nem törölhető napló-továbbítás + hiba-riasztás | Auditálhatóság |
| Időforrás | `ipa01` külső NTP-forrással (vagy a router NTP-jével) | Kerberos-stabilitás |

### F0.2 Az egyetlen rendszergazda problémája és az MSP SLA

1. A **boríték őrzője** (Varga Eszter, pénzügyi vezető) biztosítja a *szegregációt* (a kulcs nincs az igazgatónál). Tartalék-őrző / távolléti szabály: ha Varga Eszter tartósan távollétben van, a borítékok **kétkulcsos/leplombált széfben** vagy írásban kijelölt pénzügyi helyettesnél érhetők el, kizárólag az F0.2 SLA szerint.
2. A **műszaki helyettes** (kijelölt külső MSP vagy belső IT-partner) biztosítja az *üzletmenetet* (van, aki ténylegesen tudja használni a kulcsot).
3. **Vészhelyzeti SLA:** az MSP-szerződésben rögzíteni kell, hogy **ki, mennyi időn belül** (pl. 4 óra) és **milyen írásos jóváhagyással** (pl. Varga Eszter vagy a tartalék-őrző e-mail/aláírása) kapja meg az 1–3. borítékokból a szükséges kulcsot, és hogy a művelet végén a jelszócsere kötelező.

### F0.3 Ellenőrző lista (F0 végére)

- [ ] Gépek IP-címei kiosztva (0.2)
- [ ] Dolgozók listája és csoportjai (0.1)
- [ ] Kvótatervezés kész (0.3)
- [ ] Boríték-őrző, tartalék/plombált széf-szabály **és** technikai helyettes/MSP kijelölve (írásos vészhelyzeti SLA-val)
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

A FreeIPA telepítéskor az `admins` csoport már létezik. Ne próbáld újralétrehozni, és ne módosítsd a leírását rutinszerűen. A saját üzleti csoportokat ellenőrzött, újrafuttatható módon hozd létre.

```bash
set -Eeuo pipefail
kinit admin

ensure_group() {
  local name="$1" desc="$2"
  if ipa group-show "$name" >/dev/null 2>&1; then
    echo "[OK] Csoport már létezik: $name"
  else
    ipa group-add "$name" --desc="$desc"
  fi
}

ensure_group dolgozok "Minden munkatárs"
ensure_group vezetoseg "Ügyvezetés – igazgató, pénzügyi vezető"
ensure_group penzugy "Pénzügy"
ensure_group ertekesites "Értékesítés"
ensure_group marketing "Marketing"
ensure_group ugyfelszolgalat "Ügyfélszolgálat"
ensure_group logisztika "Logisztika"
ensure_group breakglass "Vészhelyzeti admin – csak jóváhagyott eljárásban"

# Az admins létezésének ellenőrzése, nem létrehozása.
ipa group-show admins >/dev/null
ipa group-find --all --raw | grep -E '^  cn:|gidnumber'
```

**Elfogadási feltétel:** minden üzleti csoport létezik, POSIX csoportként GID-del rendelkezik; az `admins` csoport változatlanul létezik.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f5-felhasznalok"></a>F5 – Felhasználók (ellenőrzött import és kezdőjelszó-kiosztás)

**Hol:** **[IPA]** (a titkok kezelése kizárólag védett admin munkaállomáson)

> A jelszófájlok ideiglenesek és érzékenyek. Preferált megoldás a vállalati titokkezelő vagy közvetlen, egyszeri jelszóátadás. A helyi fájl nem kerülhet mentésbe, verziókezelőbe vagy központi naplóba. Az SSD/CoW fájlrendszer miatt a `shred` nem tekinthető garantált fizikai törlésnek.

### F5.1 CSV-fájl tényleges létrehozása

```bash
sudo install -d -m 0700 /root/onboarding
sudo install -o root -g root -m 0600 /dev/null /root/onboarding/users.csv
sudoedit /root/onboarding/users.csv
```

A fájl tartalma (a meglévő adatállományt egészítsd ki; ne a shell-kódba illeszd):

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

### F5.2 Előellenőrzés és import

Az alábbi minta nem használ `eval`-t, ellenőrzi a csoportokat, és tagsági hiba esetén nem jelenti sikeresnek az importot. A CSV-ben vessző nem használható mezőértéken belül.

```bash
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
CSV=/root/onboarding/users.csv
[[ -s "$CSV" ]] || { echo "[HIBA] Hiányzó/üres CSV: $CSV" >&2; exit 1; }

# Előzetes adatellenőrzés – minden csoportnak léteznie kell.
tail -n +2 "$CSV" | while IFS=, read -r login ker vez email groups; do
  [[ -n "$login" && -n "$ker" && -n "$vez" && -n "$email" && -n "$groups" ]] || {
    echo "[HIBA] Hiányos CSV-sor" >&2; exit 1;
  }
  [[ "$login" =~ ^[a-z][a-z0-9._-]{1,31}$ ]] || { echo "[HIBA] Hibás login: $login"; exit 1; }
  [[ "$email" == *@*.* ]] || { echo "[HIBA] Hibás e-mail: $login"; exit 1; }
  IFS=';' read -r -a group_array <<< "$groups"
  for g in "${group_array[@]}"; do ipa group-show "$g" >/dev/null; done
done

# Import csak sikeres előellenőrzés után.
tail -n +2 "$CSV" | while IFS=, read -r login ker vez email groups; do
  if ipa user-show "$login" >/dev/null 2>&1; then
    echo "[CHECK] Létező felhasználó – attribútumokat külön ellenőrizd: $login"
  else
    # A jelszó nem kerülhet logba. A parancskimenetből csak a jelszómezőt olvassuk.
    pw="$(ipa user-add "$login" --first="$ker" --last="$vez" --email="$email" \
      --shell=/bin/bash --random | awk -F': *' '/Random password/{print $2}')"
    [[ -n "$pw" ]] || { echo "[HIBA] Jelszó generálása sikertelen: $login" >&2; exit 1; }
    printf '%s\n' "$pw" > "/root/onboarding/$login.txt"
    chmod 0600 "/root/onboarding/$login.txt"
    unset pw
  fi
  IFS=';' read -r -a group_array <<< "$groups"
  for g in "${group_array[@]}"; do
    if ! ipa group-show "$g" --all --raw | grep -Fq "uid: $login"; then
      ipa group-add-member "$g" --users="$login"
    fi
    ipa group-show "$g" --all --raw | grep -Fq "uid: $login" || {
      echo "[HIBA] Tagság ellenőrzése sikertelen: $g / $login" >&2; exit 1;
    }
  done
done
```

**Megjegyzés:** a `while` pipeline subshell-viselkedése és az IPA CLI kimeneti formátuma disztribúció/verzió függő lehet. Élesítés előtt a szkriptet tesztadatokkal validáld; nagyobb adatmennyiségnél Python `csv` modullal írt importert használj. A fenti minta nem helyettesít teljes tranzakciót.

### F5.3 Nagy Anna napi és admin fiókja

```bash
# Napi fiók – nem tagja az admins csoportnak.
ipa user-show nagy.anna >/dev/null 2>&1 ||   ipa user-add nagy.anna --first=Anna --last=Nagy --email=anna.nagy@example.com --shell=/bin/bash --random
ipa group-add-member dolgozok --users=nagy.anna
ipa group-add-member vezetoseg --users=nagy.anna

# Külön admin fiók – létrehozás csak akkor, ha még nem létezik.
ipa user-show nagy.anna-adm >/dev/null 2>&1 ||   ipa user-add nagy.anna-adm --first=Anna --last=Nagy-Admin --shell=/bin/bash --random
ipa group-add-member admins --users=nagy.anna-adm
```

### F5.4 Záróellenőrzés

```bash
ipa user-show nagy.anna
ipa user-show nagy.anna-adm
ipa group-show dolgozok
ipa group-show admins
```

A tagságot minden felhasználóra külön ellenőrizd. Az import csak akkor fogadható el, ha nincs sikertelen vagy figyelmen kívül hagyott tagságmódosítás. A kiosztott jelszóanyagok átadása után az ideiglenes fájlokat a szervezeti titokkezelési szabály szerint távolítsd el, majd ellenőrizd, hogy nem kerültek mentésbe.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f6-fs-join"></a>F6 – Fájlszerver csatlakozik az IPA-hoz

**Hol:** **[FS]** + **[IPA]**

```bash
# [FS] – telepítés és domainbe léptetés
sudo dnf install -y ipa-client nfs-utils krb5-workstation
sudo ipa-client-install --mkhomedir \
  --domain=example.com --realm=EXAMPLE.COM \
  --server=ipa01.example.com --principal=admin

# [IPA] – objektumok csak ellenőrzés után
ipa service-show nfs/fs01.example.com >/dev/null 2>&1 || ipa service-add nfs/fs01.example.com
ipa service-add-host nfs/fs01.example.com --hosts=fs01.example.com || true
ipa hostgroup-show hg-servers >/dev/null 2>&1 || ipa hostgroup-add hg-servers --desc="Szerverek"
ipa hostgroup-add-member hg-servers --hosts=fs01.example.com || true

# [FS] – a felhasználói Kerberos cache-t ne feltételezd sudo alatt.
# Kérj admin ticketet a jelenlegi felhasználóval, majd explicit cache-t adj át,
# vagy hajtsd végre a keytab-műveletet erre a célra létrehozott admin eljárással.
kinit admin
klist
sudo env KRB5CCNAME="${KRB5CCNAME:-FILE:/tmp/krb5cc_$(id -u)}" \
  ipa-getkeytab -s ipa01.example.com -p nfs/fs01.example.com -k /etc/krb5.keytab
sudo klist -k /etc/krb5.keytab | grep 'nfs/fs01.example.com'
kdestroy
```

**Fontos:** a `sudo` és a Kerberos cache-kezelés környezettől függ. Ha a `KRB5CCNAME` átadása nem működik, ne adj széles `sudo -E` jogosultságot; használj dokumentált, korlátozott admin munkamenetet. A kulcsot csak az erre kijelölt szolgáltatásfiók kezelheti.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f7-kliens-join"></a>F7 – Munkaállomások csatlakoznak

**Hol:** **[KLIENS]** + **[IPA]**

```bash
sudo dnf install -y ipa-client
sudo ipa-client-install --mkhomedir \
  --domain=example.com \
  --realm=EXAMPLE.COM \
  --server=ipa01.example.com \
  --principal=admin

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

<badge>KRITIKUS / ADATVESZTÁSI KOCKÁZAT</badge>

**Ne másold be vakon a `/dev/sdb` példát.** A lemezformázás minden meglévő adatot megsemmisíthet. Először azonosítsd a lemezt, és rögzítsd a jóváhagyott eszközútvonalat.

### F9.1 Eszközfelmérés – csak olvasás

```bash
lsblk -o NAME,PATH,SIZE,MODEL,SERIAL,TYPE,FSTYPE,UUID,MOUNTPOINTS
sudo blkid
sudo findmnt --real
sudo fdisk -l
```

A változtatási jegyben szerepeljen: eszközútvonal, modell, sorozatszám, kapacitás, meglévő partíciók, cél mountpoint és adatvesztési jóváhagyás. Ha a sorozatszám hiányzik vagy a cél nem egyértelmű, állj meg.

### F9.2 Csomagok és konfigurációmentés

```bash
sudo dnf install -y xfsprogs parted util-linux acl policycoreutils-python-utils
sudo install -d -m 0700 /root/change-backup/$(date +%F)
sudo cp -a /etc/fstab /etc/projects /etc/projid /root/change-backup/$(date +%F)/ 2>/dev/null || true
```

### F9.3 Particionálás és formázás – csak jóváhagyott célon

Az alábbi `TARGET_DISK` értéket kizárólag a leltár és a változtatási jóváhagyás alapján töltsd ki. A minta szándékosan nem választ automatikusan lemezt.

```bash
# Példa, nem futtatható alapértelmezés:
TARGET_DISK="/dev/disk/by-id/wwn-IDE-ITT-A-JÓVÁHAGYOTT-AZONOSÍTÓ"
[[ -b "$TARGET_DISK" ]] || { echo "[HIBA] Nem található céllemez" >&2; exit 1; }
readlink -f "$TARGET_DISK"
lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,MOUNTPOINTS "$TARGET_DISK"

# A következő blokk csak külön jóváhagyás után hajtható végre.
read -rp "A fenti lemez teljes tartalma törlődik. Írd be a sorozatszámot: " CONFIRM_SERIAL
ACTUAL_SERIAL="$(lsblk -dn -o SERIAL "$TARGET_DISK" | xargs)"
[[ -n "$ACTUAL_SERIAL" && "$CONFIRM_SERIAL" == "$ACTUAL_SERIAL" ]] || {
  echo "[HIBA] Sorozatszám-eltérés – megszakítva" >&2; exit 1;
}
# Csak üres, jóváhagyott lemezen, minden partíció és mount ellenőrzése után:
# sudo parted -s "$TARGET_DISK" mklabel gpt mkpart primary xfs 1MiB 100%
# sudo partprobe "$TARGET_DISK"
# udevadm settle
# PART="${TARGET_DISK}-part1"   # NVMe/SCSI by-id név esetén ellenőrizd a tényleges partíciónevet!
# sudo mkfs.xfs "$PART"
```

A partíciónevet minden eszköztípusnál ellenőrizd `lsblk` segítségével. Ne használd a fenti kommentelt formázó parancsokat, amíg az eszköz és a partíció pontos útvonala nincs külön jóváhagyva.

### F9.4 Mount UUID alapján

```bash
# A PART változót a tényleges, ellenőrzött partícióra állítsd.
PART="/dev/disk/by-id/IDE-A-PARTICIO-AZONOSITO-part1"
UUID="$(sudo blkid -s UUID -o value "$PART")"
TYPE="$(sudo blkid -s TYPE -o value "$PART")"
[[ "$TYPE" == "xfs" && -n "$UUID" ]] || { echo "[HIBA] Nem XFS vagy hiányzó UUID"; exit 1; }
sudo install -d -m 0750 /srv/share
sudo cp -a /etc/fstab "/etc/fstab.pre-fs01.$(date +%s)"
if ! grep -q "UUID=$UUID[[:space:]]" /etc/fstab; then
  echo "UUID=$UUID /srv/share xfs defaults,noatime,prjquota 0 0" | sudo tee -a /etc/fstab
fi
sudo systemctl daemon-reload
sudo mount /srv/share
findmnt --target /srv/share
sudo xfs_info /srv/share
```

**Elfogadási feltétel:** a `findmnt` a jóváhagyott UUID-t és XFS típust mutatja; a mount opciók között aktív a projektkvóta támogatás. Ne folytasd, ha a `/srv/share` csak egy üres, root fájlrendszerbeli könyvtár.

### F9.5 Projektkvóta-regiszterek

```bash
sudo touch /etc/projid /etc/projects
sudo chmod 0644 /etc/projid /etc/projects
sudo cp -a /etc/projid "/etc/projid.pre-v420.$(date +%s)"
sudo cp -a /etc/projects "/etc/projects.pre-v420.$(date +%s)"
```

A projektazonosítók legyenek egyediek, dokumentáltak és ne változzanak újrafuttatáskor. A könyvtárak létrehozása és a `project -s` beállítás az F10 része. A konfigurációt minden módosítás után ellenőrizd:

```bash
sudo xfs_quota -x -c 'state' /srv/share
sudo xfs_quota -x -c 'report -p -h' /srv/share
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f10-jogok-kvotak"></a>F10 – Könyvtárfa, jogok, kvóták

**Hol:** **[FS]**

```bash
sudo mkdir -p /srv/share/{drive,projects,iroda}

sudo chown root:dolgozok /srv/share/projects
sudo chmod 2770 /srv/share/projects
sudo setfacl -d -m g:dolgozok:rwx /srv/share/projects
sudo setfacl    -m g:dolgozok:rwx /srv/share/projects
sudo chmod +t /srv/share/projects
sudo xfs_quota -x -c 'project -s projects' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=200g projects' /srv/share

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

sudo chmod 0755 /srv/share/drive
sudo xfs_quota -x -c 'report -p -h' /srv/share
```

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f11-nfs-krb5"></a>F11 – NFS export, idmap, Kerberos

**Hol:** **[FS]** (+ **[KLIENS]**)

### F11.1 Függőségek telepítése – szolgáltatásindítás előtt

```bash
sudo dnf install -y nfs-utils gssproxy krb5-workstation policycoreutils-python-utils
```

### F11.2 Exportdefiníció

```bash
sudo cp -a /etc/exports "/etc/exports.pre-v420.$(date +%s)" 2>/dev/null || true
sudo tee /etc/exports <<'EOF'
/srv/share          *.example.com(rw,sec=krb5p,root_squash,fsid=0,crossmnt,no_subtree_check)
/srv/share/drive    *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
/srv/share/projects *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
/srv/share/iroda    *.example.com(rw,sec=krb5p,root_squash,no_subtree_check)
EOF
sudo exportfs -rav
sudo exportfs -v
```

A `*.example.com` engedélyezési tartományt csak akkor használd, ha a DNS-zóna és a hálózati tűzfal is kizárólag a szervezet megbízható klienseit engedi. Preferált a célgépek explicit felsorolása vagy hálózati szegmensre szűkítés.

### F11.3 SELinux

A `nfs_export_all_rw` globális boolean széles engedélyt adhat. Ne kapcsold be automatikusan. Először vizsgáld meg a szükséges SELinux típust és a helyi policy-t; csak dokumentált indokkal és teszttel adj írási engedélyt.

```bash
getenforce
sudo semanage fcontext -l | grep -E 'nfs|public_content' | head -n 30
# A szükséges címkézést a helyi SELinux policy alapján állítsd be.
# Példa címkézési minta csak policy-ellenőrzés után:
# sudo semanage fcontext -a -t public_content_rw_t '/srv/share(/.*)?'
# sudo restorecon -Rv /srv/share
getsebool nfs_export_all_rw
```

### F11.4 idmap és szolgáltatások

```bash
sudo tee /etc/idmapd.conf <<'EOF'
[General]
Domain = example.com
EOF
sudo systemctl enable --now gssproxy
sudo systemctl enable --now nfs-server
sudo systemctl restart nfs-idmapd 2>/dev/null || true
sudo firewall-cmd --permanent --add-service=nfs
sudo firewall-cmd --reload
sudo systemctl --no-pager --full status nfs-server gssproxy
sudo exportfs -v
```

Az `nfs-idmapd` unit elérhetősége és szerepe a disztribúció/verzió függvénye; a `systemctl` kimenetét ellenőrizd, ne tekintsd a `|| true` miatt automatikusan sikeresnek.

### F11.5 Kerberos/NFS teszt

```bash
klist
sudo klist -k /etc/krb5.keytab | grep nfs
rpcinfo -p localhost
showmount -e fs01.example.com
```

Kliensoldalon `sec=krb5p` mounttal ellenőrizd az olvasást/írást és a jogosultságokat. A `krb5p` titkosítja az NFS-forgalmat, de teljesítményköltsége lehet; ezt terheléses próbával mérd.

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

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f13-cron"></a>F13 – Mappa-automatizálás (keytab + cron)

**Hol:** **[FS]**

A provisioning feladatnak egyszerre kell idempotensnek és ellenőrzőnek lennie. A már létező könyvtár nem automatikusan jó állapot: tulajdonost, módot, projektazonosítót és kvótát is ellenőrizni kell. A példaszkript eltérés esetén hibával leáll, nem javít automatikusan ismeretlen állapotot.

```bash
sudo tee /usr/local/sbin/drive-provision.sh <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
BASE=/srv/share/drive
MOUNT=/srv/share
QUOTA=15g
LOCK=/run/lock/drive-provision.lock
HOST_FQDN=fs01.example.com
DRY=${1:-}

exec 9>"$LOCK"
flock -n 9 || { echo "[HIBA] Másik provisioning fut" >&2; exit 1; }
mountpoint -q "$MOUNT" || { echo "[HIBA] $MOUNT nincs csatolva" >&2; exit 1; }
[[ "$(findmnt -n -o FSTYPE --target "$MOUNT")" == xfs ]] || { echo "[HIBA] Nem XFS mount" >&2; exit 1; }
[[ -d "$BASE" ]] || { echo "[HIBA] Hiányzó könyvtár: $BASE" >&2; exit 1; }

export KRB5CCNAME="FILE:/run/drive-provision.krb5cc"
cleanup() { kdestroy -c "$KRB5CCNAME" >/dev/null 2>&1 || true; rm -f "${KRB5CCNAME#FILE:}"; }
trap cleanup EXIT
kinit -k -t /etc/krb5.keytab "host/$HOST_FQDN"

ipa user-find --sizelimit=0 --raw | awk -F': ' '
  /^  uid:/{if (u!="") print u,uid,gid; u=$2;uid="";gid=""}
  /^  uidnumber:/{uid=$2}
  /^  gidnumber:/{gid=$2}
  END{if(u!="") print u,uid,gid}
' | while read -r login uid gid; do
  [[ "$login" == admin || "$login" == *-adm ]] && continue
  [[ "$login" =~ ^[a-z][a-z0-9._-]{1,31}$ ]] || { echo "[HIBA] Hibás login: $login" >&2; exit 1; }
  [[ "$uid" =~ ^[0-9]+$ && "$gid" =~ ^[0-9]+$ ]] || { echo "[HIBA] Hiányzó/hibás UID/GID: $login" >&2; exit 1; }
  dir="$BASE/$login"
  pid=$((300000 + uid))
  name="drive-$login"

  # Ütközések ellenőrzése – eltérő hozzárendelésnél megállunk.
  if grep -qE "^[^:]+:$pid$" /etc/projid && ! grep -qxF "$name:$pid" /etc/projid; then
    echo "[HIBA] Projekt-ID ütközés: $pid" >&2; exit 1
  fi
  if grep -qE "^$pid:" /etc/projects && ! grep -qxF "$pid:$dir" /etc/projects; then
    echo "[HIBA] Projektútvonal ütközés: $pid" >&2; exit 1
  fi
  if grep -qE "^$name:" /etc/projid && ! grep -qxF "$name:$pid" /etc/projid; then
    echo "[HIBA] Projektnév ütközés: $name" >&2; exit 1
  fi

  if [[ -e "$dir" ]]; then
    [[ -d "$dir" && ! -L "$dir" ]] || { echo "[HIBA] Nem könyvtár vagy symlink: $dir" >&2; exit 1; }
    owner="$(stat -c %u "$dir")"; mode="$(stat -c %a "$dir")"
    [[ "$owner" == "$uid" && "$mode" == 700 ]] || {
      echo "[HIBA] Meglévő home eltérő tulajdonos/mód: $dir uid=$owner mode=$mode" >&2; exit 1;
    }
    echo "[CHECK] Meglévő home valid: $login"
  else
    echo "[PLAN] Új home: $login uid=$uid gid=$gid project=$pid"
    [[ "$DRY" == --dry-run ]] && continue
    install -d -o "$uid" -g "$gid" -m 0700 "$dir"
  fi

  if [[ "$DRY" != --dry-run ]]; then
    grep -qxF "$name:$pid" /etc/projid || printf '%s:%s\n' "$name" "$pid" >> /etc/projid
    grep -qxF "$pid:$dir" /etc/projects || printf '%s:%s\n' "$pid" "$dir" >> /etc/projects
    xfs_quota -x -c "project -s $name" "$MOUNT"
    xfs_quota -x -c "limit -p bhard=$QUOTA $name" "$MOUNT"
    xfs_quota -x -c 'report -p -h' "$MOUNT" | grep -F "$name"
  fi
done
EOF
sudo chown root:root /usr/local/sbin/drive-provision.sh
sudo chmod 0750 /usr/local/sbin/drive-provision.sh
sudo /usr/local/sbin/drive-provision.sh --dry-run
# Éles futtatás csak a dry-run eredményének felülvizsgálata után:
# sudo /usr/local/sbin/drive-provision.sh
```

**Fontos korlát:** az IPA CLI nyers kimenetének awk-feldolgozása verziófüggő; az éles változatban célszerű az IPA JSON kimenetét feldolgozó Python implementáció. A cron csak a tesztelt scriptre mutathat. A `set -e` pipeline-hibakezelését és a tényleges exit code-ot próbafuttatással ellenőrizd.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f14-kliens-teszt"></a>F14 – Kliens-tesztek (pozitív és negatív)

**Hol:** **[KLIENS]** és **[FS]**

```bash
sudo sss_cache -E
cd /drive/$USER && echo "teszt $(date)" > proba.txt
ls /projects
ls /iroda/ugyfelszolgalat    # SIKERES kell legyen
ls /iroda/penzugy            # Permission denied kell legyen!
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

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f17-mentes"></a>F17 – Mentés, off-site, visszaállítás, monitoring (`restic`)

**Hol:** **[FS]** és **[IPA]**

### F17.0 Mentési szabályok és előfeltételek

- A `/srv/share` adatfájlrendszernek és a `/mnt/backup` célfájlrendszernek is csatolva kell lennie.
- A mountpoint létezése önmagában nem elég: UUID, fájlrendszertípus és elvárt mount opció ellenőrzése szükséges.
- Minden mentési folyamat kapjon `flock` zárolást, `set -Eeuo pipefail`-t, időbélyeges naplót és exit code-ot.
- A `restic backup` sikerét snapshot ID-vel és `restic snapshots` lekérdezéssel ellenőrizd.
- Az XFS project quota állapotát külön mentsd: `/etc/projects`, `/etc/projid`, `/etc/fstab`, valamint a kvótajelentés és a mount beállítások.
- Az off-site `restic copy` nem hoz létre önmagában S3 Object Lock/WORM szabályt. A szolgáltatói bucket retention, Object Lock, verziózás és törlésvédelem külön konfigurálandó és tesztelendő.

### F17.1 Helyi repository és mentési script [FS]

```bash
sudo dnf install -y restic util-linux
sudo install -d -m 0700 /etc/restic
sudo sh -c 'umask 077; openssl rand -base64 32 > /etc/restic/fs01.pass'
sudo chmod 0600 /etc/restic/fs01.pass
sudo install -d -m 0700 /mnt/backup

sudo tee /etc/restic/fs01.env <<'EOF'
RESTIC_REPOSITORY=/mnt/backup/restic-fs01
RESTIC_PASSWORD_FILE=/etc/restic/fs01.pass
EOF
sudo chmod 0600 /etc/restic/fs01.env

sudo tee /usr/local/sbin/fs01-backup.sh <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
LOCK=/run/lock/fs01-backup.lock
exec 9>"$LOCK"
flock -n 9 || { echo "[HIBA] Másik backup fut" >&2; exit 1; }

mountpoint -q /srv/share || { echo "[HIBA] /srv/share nincs csatolva" >&2; exit 1; }
mountpoint -q /mnt/backup || { echo "[HIBA] /mnt/backup nincs csatolva" >&2; exit 1; }
SRC_UUID="$(findmnt -n -o UUID --target /srv/share)"
DST_UUID="$(findmnt -n -o UUID --target /mnt/backup)"
[[ -n "$SRC_UUID" && -n "$DST_UUID" && "$SRC_UUID" != "$DST_UUID" ]] || {
  echo "[HIBA] Forrás/cél UUID üres vagy azonos" >&2; exit 1;
}
[[ -r /etc/restic/fs01.pass && -r /etc/restic/fs01.env ]] || exit 1
set -a; . /etc/restic/fs01.env; set +a

# Fájladatok és metaadatok.
restic backup /srv/share /etc/projects /etc/projid /etc/fstab \
  --tag daily --host fs01
# Külön kvótaállapot-jelentés, mert a restic nem rekonstruálja önmagában az XFS quota DB-t.
xfs_quota -x -c 'report -p -h' /srv/share > /var/log/fs01-xfs-quota-report.txt
restic backup /var/log/fs01-xfs-quota-report.txt --tag quota-state --host fs01
restic snapshots --latest 1
restic check
restic forget --keep-daily 14 --keep-weekly 8 --keep-monthly 6 --prune
EOF
sudo chown root:root /usr/local/sbin/fs01-backup.sh
sudo chmod 0750 /usr/local/sbin/fs01-backup.sh
```

A fenti scriptben a `restic check` minden napi futtatása jelentős I/O-t okozhat; nagyobb repository esetén a teljes ellenőrzést külön heti feladatként futtasd, a napi feladatban pedig a backup exit code és snapshot ellenőrzés maradjon.

### F17.2 Cron és logrotate

```bash
sudo tee /etc/cron.d/fs01-backup <<'EOF'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
0 3 * * * root /usr/local/sbin/fs01-backup.sh >> /var/log/fs01-backup.log 2>&1
EOF
sudo chmod 0644 /etc/cron.d/fs01-backup

sudo tee /etc/logrotate.d/fs01-backup <<'EOF'
/var/log/fs01-*.log /var/log/ipa-inbox.log {
    daily
    rotate 30
    compress
    missingok
    notifempty
    create 0600 root root
}
EOF
```

### F17.3 Off-site repository [FS]

```bash
sudo install -m 0600 /dev/null /etc/restic/fs01-offsite.env
sudoedit /etc/restic/fs01-offsite.env
sudo sh -c 'umask 077; openssl rand -base64 32 > /etc/restic/fs01-offsite.pass'
sudo chmod 0600 /etc/restic/fs01-offsite.env /etc/restic/fs01-offsite.pass
```

Az env fájlban a szolgáltató hivatalos endpointja és hozzáférése szerepeljen. Ne commitold Gitbe, ne küldd e-mailben. Az S3 kulcs csak a szükséges buckethez és műveletekhez férjen hozzá.

```bash
sudo tee /usr/local/sbin/fs01-offsite-sync.sh <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
exec 9>/run/lock/fs01-offsite.lock
flock -n 9 || { echo "[HIBA] Off-site sync már fut" >&2; exit 1; }
mountpoint -q /mnt/backup || { echo "[HIBA] Helyi backup mount hiányzik" >&2; exit 1; }
set -a; . /etc/restic/fs01-offsite.env; set +a
restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass \
  copy --from-repo /mnt/backup/restic-fs01 --from-password-file /etc/restic/fs01.pass
restic -r "$RESTIC_REPOSITORY" --password-file /etc/restic/fs01-offsite.pass check
EOF
sudo chmod 0750 /usr/local/sbin/fs01-offsite-sync.sh
```

**WORM-ellenőrzés:** a szolgáltatói konzolban bizonyítsd, hogy Object Lock/retention aktív, a retention idő megfelelő, a jogosulatlan törlés tiltott, és a rendszergazdai kulcs kompromittálódása esetén is van külön védelmi kontroll. A szolgáltatói beállítások nélkül a tárhely nem nevezhető WORM-nak.

### F17.4 IPA-mentés biztonságos átadása

**Kritikus szabály:** az eredeti IPA backupot csak akkor törölheted, ha a titkosított archívum létrejött, ellenőrizhető, az SFTP átadás sikeres volt, és a céloldali hash megegyezik. Sikertelen átadásnál minden forrásfájl megmarad.

A céloldali inbox archiváló folyamat a `.part` fájlt nem törli automatikusan, ha célütközés van. A hash-ellenőrzés és a célfájl atomikus átnevezése kötelező.

```bash
# [FS] Céloldali archiváló – azonos nevű, eltérő hashű fájl esetén megáll.
sudo tee /usr/local/sbin/ipa-inbox-archive.sh <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
mountpoint -q /mnt/backup || { echo "[HIBA] Backup mount hiányzik" >&2; exit 1; }
shopt -s nullglob
for f in /srv/ipa-inbox/*.gpg; do
  [[ -f "$f" ]] || continue
  base=$(basename "$f")
  dest="/mnt/backup/ipa/$base"
  if [[ -e "$dest" ]]; then
    echo "[HIBA] Célfájl már létezik; automatikus törlés tilos: $dest" >&2
    exit 1
  fi
  tmp="$dest.incoming.$$"
  install -o root -g root -m 0440 "$f" "$tmp"
  sync "$tmp"
  cmp -s "$f" "$tmp" || { rm -f "$tmp"; echo "[HIBA] Másolat eltér" >&2; exit 1; }
  mv -n "$tmp" "$dest"
  sync "$(dirname "$dest")"
  sha256sum "$f" "$dest"
  rm -- "$f"
done
EOF
sudo chmod 0750 /usr/local/sbin/ipa-inbox-archive.sh
```

**[IPA]** oldalon:

```bash
set -Eeuo pipefail
sudo ipa-backup
LATEST="$(sudo find /var/lib/ipa/backup -maxdepth 1 -type d -name 'ipa-full-*' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)"
[[ -n "$LATEST" && -d "$LATEST" ]] || { echo "[HIBA] Nem található friss IPA backup" >&2; exit 1; }

sudo install -d -m 0700 /root/ipa-transfer
sudo install -m 0600 /dev/null /root/ipa-transfer/ipa-backup.pass
sudo bash -c 'read -rsp "Archívumjelszó: " P; echo; printf "%s" "$P" > /root/ipa-transfer/ipa-backup.pass; unset P'
OUT="/root/ipa-transfer/ipa-backup-$(date -u +%Y%m%dT%H%M%SZ).tar.gz.gpg"
BASE=$(basename "$OUT")

# Pipefail a teljes pipeline-ra érvényes.
sudo bash -o pipefail -c 'tar -C "$1" -czf - "$2" | gpg --symmetric --cipher-algo AES256 --batch --pinentry-mode loopback --passphrase-file /root/ipa-transfer/ipa-backup.pass -o "$3"' _ \
  "$(dirname "$LATEST")" "$(basename "$LATEST")" "$OUT"
sudo test -s "$OUT"
sudo gpg --list-packets "$OUT" >/dev/null
LOCAL_HASH=$(sudo sha256sum "$OUT" | awk '{print $1}')

# .part feltöltés; a rename csak sikeres SFTP esetén fut le.
sudo sftp -i /root/.ssh/id_ipa_backup -b - backupcopy@fs01.example.com <<EOF
put "$OUT" "$BASE.part"
rename "$BASE.part" "$BASE"
EOF

# Céloldali SHA256-ot külön csatornán/ellenőrző paranccsal kell visszaolvasni.
# Csak egyező céloldali hash és archiválási napló után engedélyezett a forrás törlése.
echo "Helyi SHA256: $LOCAL_HASH"
echo "Ellenőrizd a céloldali hash-t és az archiválási naplót. Törlés csak ezután!"
# TILOS automatikusan rm -rf-fel törölni a LATEST könyvtárat.
```

A fenti folyamat szándékosan nem törli automatikusan a forrás backupot vagy a titkosított archívumot. A takarítás külön jóváhagyott lépés, ellenőrzött második példány után. A `shred` SSD/CoW fájlrendszeren nem garantál fizikai törlést; titokkezelési és kulcsmegsemmisítési eljárást használj.

### F17.5 Fájlszerver-visszaállítás

1. Izolált tesztgép vagy külön restore célkönyvtár.
2. Helyi vagy off-site repository elérhetőségének és jelszavának ellenőrzése.
3. `restic snapshots` – a kiválasztott snapshot azonosítása.
4. Restore nem éles `/srv/restore` útvonalra.
5. ACL/xattr ellenőrzés (`getfacl`, `getfattr`), tulajdonosok és fájlszám ellenőrzése.
6. XFS projektkvóta-regiszterek visszaállítása (`/etc/projects`, `/etc/projid`, `/etc/fstab`), mount opció `prjquota`, projektbeállítások újraszinkronizálása és `xfs_quota report`.
7. NFS export, SELinux, automount, Kerberos és pozitív/negatív kliens-tesztek.
8. Visszaállítási jegyzőkönyv és eltérések rögzítése.

### F17.6 FreeIPA-visszaállítás

A FreeIPA backupot támogatott FreeIPA eljárással, kompatibilis verziójú és megfelelően előkészített tesztgép/új szerver célon állítsd vissza. A konkrét `ipa-restore` parancs és előfeltételei a telepített FreeIPA verzió dokumentációja szerint ellenőrzendők. A teljes restore előtt DNS, idő, hostname, realm, backupverzió és szolgáltatásállapot ellenőrzése kötelező. Ne kísérletezz éles IPA-n.

### F17.7 Heti repository ellenőrzés és negyedéves restore

- Heti `restic check` (szükség szerint `--read-data-subset`), exit code és jelentés mentése.
- Negyedévente fájlszerver-restore mintavétellel.
- Félévente teljes FreeIPA restore teszt izolált környezetben.
- Évente teljes üzletmenet-folytonossági próba, ha a kockázati besorolás ezt indokolja.

### F17.8 Monitoring és riasztás

A naplóban kulcsszavak keresése önmagában nem elég. Figyeld:

- utolsó sikeres backup snapshot időpontját;
- backup, check és off-site sync exit code-ját;
- az off-site utolsó sikeres másolásának idejét;
- repository elérhetőséget és szabad tárhelyet;
- cron/systemd timer utolsó futását;
- restore teszt eredményét;
- riasztási csatorna működését.

A monitoring eszköz legyen független a mentett szervertől, és a helyi admin ne tudja nyom nélkül törölni a központi naplót. Hetente teszteld a riasztást mesterséges teszteseménnyel.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="f18-dokumentacio"></a>F18 – Dokumentáció, átadás, szeparált vészhelyzeti borítékok

1. **1. boríték:** `breakglass-adm` aktiválási adatai és az aktiválás/visszazárás eljárása.
2. **2. boríték:** IPA helyreállításhoz szükséges Directory Manager és admin hozzáférési eljárás.
3. **3. boríték:** a helyi és off-site repository jelszó-visszaállítási adatai, titkosítási kulcsok hozzáférési eljárása.

A borítékokban ne legyen szükségtelenül egy helyen minden S3 admin hitelesítő adat és minden backup jelszó. Használj külön jogosultsági tartományt, titokkezelőt, két személyes hozzáférést és rotációs naplót. A titkosítási kulcs elvesztése a mentés visszaállíthatatlanságát okozhatja.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="9-forgato"></a>F19 – Üzemeltetési forgatókönyvek (S1–S6)

- **S1:** új munkatárs (13 → 14 fiók), F5.2 + `drive-provision.sh` + `shred -u`.
- **S2:** kilépő munkatárs, tiltás, adatátadás, kvóta `0`, írásos GDPR/WORM-megőrzési kivétel.
- **S3:** kvótaellenőrzés, takarítás vagy indokolt emelés.
- **S4:** csoportváltás + `sss_cache -E`.
- **S5 (zsarolóvírus & rollback/abort):** incidenskezelési terv aktiválása → érintett gépek izolálása → mentési hitelesítő adatok védelme → `.part` fájlok megőrzése és vizsgálata → repository állapot ellenőrzése. `restic unlock` csak akkor, ha nincs aktív folyamat és a lock tulajdonosa/állapota tisztázott.
- **S6 (negyedéves):** `admins`/sudo/HBAC felülvizsgálat, helyi + off-site restore, WORM-retention és költség, monitoring riasztási próba, **a borítékok plombájának/sorszámának fizikai ellenőrzése**.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="10-tanulsagok"></a>F20 – Tanulságok összefoglalása

| Tanulság | Honnan jön | Mit tegyél |
|---|---|---|
| IP-alapú `from=` stabilabb | F17.4 | Ne támaszkodj fordított DNS-re az `authorized_keys`-ben |
| `shred` fájlra való | F17.4, F17.7 | Archívumfájlra `shred -u`, könyvtárra `rm -rf` |
| Csendes mentési hiba = nincs mentés | F17.8 | Futásállapot, snapshot-frissesség, exit code és riasztási próba |
| Plombázott széf ellenőrizhető | F0.2, F19 | S6-ban sorszám/plomba-ellenőrzés |

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## <a id="11-checklist"></a>F21 – Összesítő ellenőrzőlista

- [ ] F-1 előfeltételek, változtatási jegy és visszaállási terv elfogadva
- [ ] F0–F8 identitás- és gépobjektumok ellenőrizve
- [ ] F9 adatlemez azonosítója és UUID-je dokumentálva; formázás külön jóváhagyással történt
- [ ] F10 ACL-ek, tulajdonosok, sticky bit üzleti indoka ellenőrizve
- [ ] F11 NFSv4/Kerberos/SELinux tesztek sikeresek
- [ ] F12 automount és F13 provisioning tesztelve
- [ ] F14 pozitív és negatív hozzáférési tesztek bizonyítéka megvan
- [ ] F15 sudo és F16 HBAC legkisebb jogosultság szerint ellenőrizve
- [ ] F17 helyi és off-site backup sikeres, forrás- és célmount UUID ellenőrzött
- [ ] XFS project quota konfiguráció külön mentve és restore során újraépíthető
- [ ] IPA backup átadás hash alapján ellenőrzött; automatikus forrástörlés nincs
- [ ] Restore próba sikeres, RTO/RPO mérés rögzítve
- [ ] Monitoring, logrotate, központi naplózás és riasztási próba működik
- [ ] F18 dokumentáció, titokkezelés, RACI és MSP SLA jóváhagyva
- [ ] F22 DR terv és F23 kontrollok teljesülnek

---

## <a id="f22-dr"></a>F22 – Katasztrófa-helyreállítási terv (DR)

### F22.1 Célértékek – jóváhagyandó üzleti paraméterek

Az alábbiak kiinduló célértékek, nem garantált szolgáltatási szintek. Az üzleti vezetésnek és az MSP-nek jóvá kell hagynia őket.

| Szolgáltatás | Kezdő RTO-cél | Kezdő RPO-cél | Megjegyzés |
|---|---:|---:|---|
| FreeIPA / DNS / Kerberos | 8 óra | 24 óra | A hitelesítés kiesése minden klienst érint |
| Fájlszerver | 8 óra | 24 óra | Az utolsó sikeres off-site mentéshez kötött |
| Munkaállomás hozzáférés | 1 munkanap | N/A | Kliens újracsatlakoztatás és cache függő |

- **RTO:** mennyi idő alatt kell a szolgáltatást visszaállítani.
- **RPO:** mekkora adatvesztés fogadható el időben mérve.
- A ténylegesen elérhető RPO-t a mentési gyakoriság és az off-site másolás utolsó sikeres ideje határozza meg.

### F22.2 Fájlszerver teljes helyreállítás – magas szintű runbook

1. Incidens bejelentése, idővonal és felelős kijelölése.
2. Érintett rendszerek izolálása, bizonyítékok megőrzése; fertőzött rendszerről ne indíts visszaállítást.
3. Tiszta, támogatott OS telepítése és biztonsági frissítése.
4. A megfelelő backup repository és titkosítási kulcs elérhetőségének ellenőrzése két személy részvételével.
5. Legutolsó tiszta snapshot kiválasztása; restore külön célra.
6. Fájlszám, adatmennyiség, ACL, xattr, tulajdonos és integritás ellenőrzése.
7. XFS mount UUID, `prjquota`, `/etc/projects`, `/etc/projid`, project ID-k és hard limit visszaállítása.
8. FreeIPA tagság, NFS service principal, keytab, export, SELinux, firewall és automount ellenőrzése.
9. Kliensoldali Kerberos ticket, NFS `sec=krb5p`, pozitív/negatív jogosultság és kvótateszt.
10. Üzleti jóváhagyás után forgalom visszaengedése.
11. Utólagos incidensjelentés, adatvesztés és RTO/RPO tényleges mérése.

### F22.3 FreeIPA helyreállítás

- Tiszta, támogatott és a backup verziójával kompatibilis rendszer szükséges.
- A helyreállítási eljárás a FreeIPA hivatalos, telepített verzióhoz tartozó dokumentációja szerint történjen.
- DNS, időszinkron, hostname, realm és hálózat előfeltétel.
- Restore után ellenőrizd: `ipa ping`, `ipa-healthcheck`, DNS rekordok, Kerberos `kinit`, host/service principalok, HBAC, sudo, automount és kliens bejelentkezés.
- A tesztelt helyreállítás nem végezhető egyedüli éles IPA szerveren.

### F22.4 DR-próba jegyzőkönyv

| Mező | Kitöltendő |
|---|---|
| Próba dátuma | YYYY-MM-DD |
| Végrehajtó / megfigyelő | név / szerepkör |
| Restore forrás snapshot | ID + időpont |
| Célkörnyezet | izolált VM / hálózat |
| Kezdés / befejezés | időbélyeg |
| Mért RTO | óra/perc |
| Mért RPO | időtartam |
| ACL/xattr ellenőrzés | sikeres / hibás |
| XFS quota ellenőrzés | sikeres / hibás |
| IPA/NFS/Kerberos teszt | sikeres / hibás |
| Eltérések és javító intézkedések | részletek + felelős + határidő |
| Jóváhagyás | üzleti tulajdonos + IT |

---

## <a id="f23-kontrollok"></a>F23 – Üzemeltetési kontrollok és elfogadási kritériumok

### F23.1 Felelősségi mátrix (RACI)

| Tevékenység | Üzleti tulajdonos | Belső admin | MSP | Adatgazda |
|---|---|---|---|---|
| Hozzáférés jóváhagyása | A | R | C | C |
| Technikai végrehajtás | I | R | R/C | I |
| Mentés ellenőrzése | I | R | R | I |
| Restore jóváhagyás | A | R | R | C |
| Adatmegőrzés/törlés | A | C | C | R |
| Negyedéves hozzáférés-felülvizsgálat | A | R | C | R |

R = Responsible, A = Accountable, C = Consulted, I = Informed. Minden sorhoz név szerinti felelőst kell rendelni.

### F23.2 Employee lifecycle

- **Belépés:** írásos igény, vezetői jóváhagyás, egyedi fiók, csoporttagság, home, kvóta, átadási jegyzőkönyv.
- **Munkakörváltás:** régi csoporttagságok eltávolítása, új jogosultságok jóváhagyása, adatgazdai felülvizsgálat.
- **Távollét:** ideiglenes tiltás vagy hozzáférés-korlátozás dokumentált időtartammal.
- **Kilépés:** azonnali hozzáférés-visszavonás, aktív ticket/session kezelése, adatátadás, megőrzési/törlési döntés, auditnapló.
- **Negyedévente:** csoportok, `admins`, sudo, HBAC, szolgáltatásfiókok és gépobjektumok felülvizsgálata.

### F23.3 Változáskezelés

Minden éles módosításhoz legyen: egyedi change ID, üzleti indok, kockázat, jóváhagyó, végrehajtó, időablak, előfeltétel, teszt, rollback, utóellenőrzés és lezárási jegyzőkönyv. Sürgős változás utólagos jóváhagyása is dokumentálandó.

### F23.4 Minimális elfogadási kritériumok

A rendszer csak akkor adható át, ha:

1. Minden dolgozó a saját home könyvtárát éri el; más dolgozó home-ját nem tudja listázni vagy olvasni.
2. A csoportmegosztások hozzáférési tesztje pozitív és negatív esetben is megfelel.
3. A kvóták túllépése a várt módon blokkolja az írást; a kvóta riport dokumentált.
4. Kerberos `krb5p` mount működik és a kliensforgalom titkosított.
5. A FreeIPA sudo/HBAC szabályok a legkisebb jogosultság elvét követik.
6. Helyi és off-site mentés sikeres, és legalább egy fájlrestore bizonyított.
7. XFS projektkvóta-konfiguráció helyreállítása dokumentált és tesztelt.
8. A monitoring riasztást küld teszthiba esetén.
9. RTO/RPO célok, MSP SLA, RACI és adatmegőrzési szabály jóváhagyott.

### F23.5 Nyitott döntések az élesítés előtt

- GB vagy GiB legyen a végleges kvótaegység?
- A `/projects` sticky bit üzletileg szükséges-e? A sticky bit megakadályozhatja más felhasználó fájljának törlését/átnevezését.
- Pontosan mely munkaállomások férhetnek hozzá az NFS exportokhoz?
- Mekkora az off-site WORM retenció, havi költségkeret és törlési/megőrzési jogalap?
- Ki az adatgazda minden megosztásnál?
- Mi a végleges RTO/RPO, SLA és incidenskezelési idő?
- Hogyan történik a titkok rotációja és a kulcsvesztés elleni védelem?

**GDPR-megjegyzés:** a WORM, a borítékos jelszókezelés és egy adott megőrzési idő önmagában nem jelent GDPR-megfelelést. Szükséges a jogalap, célhoz kötöttség, adatminimalizálás, megőrzési idő, érintetti jogok, adatfeldolgozói szerződés, adatlokáció, hozzáférési napló és titkosítási kulcs-életciklus dokumentálása.

[↑ Tartalomjegyzék](#tartalomjegyzek)

---

## v4.20 kiadási megjegyzés

Ez a dokumentum technikailag átdolgozott oktatási kiadás. A parancsblokkok nem tekinthetők minden RHEL 9 minor verzión és FreeIPA kiadáson automatikusan validáltnak. Élesítés előtt kötelező a tesztkörnyezetes végrehajtás, a disztribúcióspecifikus dokumentáció ellenőrzése, a biztonsági felülvizsgálat és a teljes visszaállítási próba. A v4.20 nem állítja, hogy a teljes rendszer tesztfuttatása megtörtént.
