# FreeIPA + fájlszerver – gyakorlati tananyag nulláról (v4.0)

> **Kinek szól:** kollégáknak, akik a v1–v3 kisokönyvek alapján most végig akarják csinálni a teljes rendszert egy kis cégben.
> **Mit tanulsz:** a rendszer felépítését időbeli sorrendben: a tervezéstől a napi üzemeltetésig.
> **Verzió:** 4.0 · **Dátum:** 2026-12-24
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

## 0. A cég, akiről szól a tananyag

**Példa Kft.** – tíz fős, kis irodai cég. Az ügyvezetés a cég igazgatója, aki egyben az **egyetlen rendszergazda** is. Nincs külön IT-osztály. A rendszergazdai munkát az igazgató végzi, mellette a napi üzemeltetésre kevés idő jut.

Ez a helyzet hordozza a tananyag legfontosabb tanulságát: **egy ember nem lehet egyszerre igazgató, rendszergazda és a helyettesítése.** A tananyag minden fázisánál megmutatja, hogyan kezelhető ez biztonságosan.

### 0.1 Dolgozók és szerepek

| # | Login | Név | Beosztás | Csoportok |
|---|---|---|---|---|
| 1 | `nagy.anna` | Nagy Anna | Igazgató, **rendszergazda** | `dolgozok`, `vezetoseg`, `admins` |
| 2 | `varga.eszter` | Varga Eszter | Pénzügyi vezető | `dolgozok`, `penzugy`, `vezetoseg` |
| 3 | `fekete.gabor` | Fekete Gábor | Pénzügyi asszisztens | `dolgozok`, `penzugy` |
| 4 | `szabo.mark` | Szabó Márk | Értékesítési vezető | `dolgozok`, `ertekesites` |
| 5 | `toth.reka` | Tóth Réka | Értékesítő | `dolgozok`, `ertekesites` |
| 6 | `lakatos.dora` | Lakatos Dóra | Marketing vezető | `dolgozok`, `marketing` |
| 7 | `kiss.bence` | Kiss Bence | Grafikus, marketing | `dolgozok`, `marketing` |
| 8 | `molnar.adam` | Molnár Ádám | Ügyfélszolgálati vezető | `dolgozok`, `ugyfelszolgalat` |
| 9 | `papp.lilla` | Papp Lilla | Ügyfélszolgálati munkatárs | `dolgozok`, `ugyfelszolgalat` |
| 10 | `horvath.zsolt` | Horváth Zsolt | Logisztikai ügyintéző | `dolgozok`, `logisztika` |

Speciális fiók, amit minden cégnél érdemes létrehozni:

| Login | Mire való | Csoport |
|---|---|---|
| `breakglass-adm` | Vészhelyzeti admin. Normál időben **le van tiltva**. | `admins`, `breakglass` |

### 0.2 Gépek

| Név | Szerep | IP-cím | Megjegyzés |
|---|---|---|---|
| `ipa01.example.com` | FreeIPA-szerver | 192.168.10.10 | Központi azonosítás |
| `fs01.example.com` | Fájlszerver | 192.168.10.20 | `/drive`, `/projects`, `/iroda` |
| `ws-nagy-anna.example.com` | Igazgatói gép (admin) | 192.168.10.101 | Admin munkaállomás |
| `ws-varga-eszter.example.com` | Munkaállomás | 192.168.10.102 | |
| … | … | 192.168.10.103–110 | A többi munkaállomás ugyanígy, `ws-<vezeteknev>-<keresztnev>` névvel |

A munkaállomások neve a login-ból képződik, pontot kötőjelre cserélve: `nagy.anna` → `ws-nagy-anna`.

**Hálózat:** `192.168.10.0/24`, átjáró és DNS-továbbító: `192.168.10.1`.

### 0.3 Kvóta-tervezés (fontos számítás)

A kvótákat **nem lehet** úgy beállítani, hogy összegük meghaladja a fizikai lemezt. Erre a tananyagban a számolás is része.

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

**Lemez:** 1 TB (`/dev/sdb`). A kvóták összege (550 GB) a lemez felét adja. A maradék hely a snapshotoknak, a naplóknak és a növekedésnek marad. Ez a helyes tervezés.

**Tanulság:** ha a kvóták összege meghaladja a lemezt, a rendszer futni fog, de egy-egy nagy fájl után a munka megáll.

---

## 1. Fázisok áttekintése

| Fázis | Mit csinálsz | Hol | Becsült idő |
|---|---|---|---|
| F0 | Tervezés, döntések | papíron | 1–2 óra |
| F1 | Alap OS, hálózat, idő, DNS | [IPA] [FS] [KLIENS] | 2 óra |
| F2 | FreeIPA telepítése | [IPA] | 1 óra |
| F3 | IPA alapbeállítás, jelszópolitika, vészhelyzeti admin | [IPA] | 1 óra |
| F4 | Csoportok | [IPA] | 30 perc |
| F5 | Felhasználók | [IPA] | 1 óra |
| F6 | Fájlszerver csatlakozik az IPA-hoz | [FS] + [IPA] | 1 óra |
| F7 | Munkaállomások csatlakoznak | [KLIENS] + [IPA] | 1 óra |
| F8 | Gépcsoportok feltöltése | [IPA] | 15 perc |
| F9 | Lemez, XFS, prjquota | [FS] | 1 óra |
| F10 | Könyvtárfa, jogok, kvóták | [FS] | 1 óra |
| F11 | NFS export, idmap, Kerberos | [FS] | 1 óra |
| F12 | Automount térképek | [IPA] | 1 óra |
| F13 | Kliens-tesztek | [KLIENS] + [FS] (ellenőrzés) | 1 óra |
| F14 | Mappa-automatizálás (cron) | [FS] | 1 óra |
| F15 | Sudo-szabályok | [IPA] | 1 óra |
| F16 | HBAC-szabályok, `allow_all` tiltása | [IPA] | 1 óra |
| F17 | Mentés és visszaállítási próba | [FS] + [IPA] | 2 óra |
| F18 | Dokumentáció, átadás, vészhelyzeti boríték | minden | 1 óra |

Utána: **S1–S6 üzemeltetési forgatókönyvek**, a 9. fejezetben.

---

## F0 – Tervezés (papíron, gépek nélkül)

**Hol:** nincs gép. Papír, táblázat.
**Miért:** a későbbi hibák 80%-a rossz tervezésből jön. Itt döntsd el a dolgokat, mielőtt bármit telepítesz.

### F0.1 Döntések

| Kérdés | Döntés | Indok |
|---|---|---|
| Realm / domain | `EXAMPLE.COM` / `example.com` | Egy cég, egy domain |
| Névadás | Login: `vezeteknev.keresztnev`, admin: `+ -adm` | Egyértelmű, keresésbarát |
| Csoportok | Szerep szerint (`penzugy`, `marketing`…) | Jogot csoport kap |
| Kvóta | Lásd 0.3 | Lemez-tervezés |
| Titkosítás | `sec=krb5p` | Hálózaton is titkosított |
| Adminok száma | **Kettő** (igazgató + vészhelyzeti) | Egy ember = egy hibapont |
| Mentés | Napi helyi + heti külső lemez | Visszaállíthatóság |

### F0.2 Az egyetlen rendszergazda problémája

Nagy Anna az igazgató és az egyetlen admin. Ha szabadságra megy, vagy elérhetetlen, a cég nem tud változtatni a rendszeren. Ezért:

1. **A vészhelyzeti admin** (`breakglass-adm`) jelszavát borítékba zárva, **Varga Eszter** (pénzügyi vezető) őrzi. Nem Anna.
2. A borítékot csak akkor nyitják ki, ha Anna nem elérhető. A nyitás tényét naplózni kell.
3. Havonta ellenőrizni kell, hogy a vészhelyzeti fiók **le van-e tiltva** (normál állapot).

**Tanulság:** a biztonság nem technikai kérdés, hanem szervezési. A rendszer csak azt tudja megvalósítani, amit a szervezet eldönt.

### F0.3 Ellenőrző lista (F0 végére)

- [ ] Gépek IP-címei kiosztva (0.2)
- [ ] Dolgozók listája és csoportjai (0.1)
- [ ] Kvótatervezés kész (0.3)
- [ ] A vészhelyzeti admin jelszavának őrzője kijelölve

---

## F1 – Alap OS, hálózat, idő, DNS

**Hol:** mindhárom gépen. Egy-egy gépen külön-külön. **[IPA] [FS] [KLIENS]**

### F1.1 Hosztnév és statikus IP [IPA] [FS] [KLIENS]

Minden gépen állítsd be a teljes nevet. A FreeIPA a teljes nevet (FQDN) használja, a rövid nevet nem.

```bash
# példa: az IPA-szerveren
sudo hostnamectl set-hostname ipa01.example.com
```

Statikus IP beállítása (NetworkManager):

```bash
sudo nmcli con mod "Wired connection 1" \
  ipv4.addresses 192.168.10.10/24 \
  ipv4.gateway 192.168.10.1 \
  ipv4.dns 127.0.0.1 \
  ipv4.method manual
sudo nmcli con up "Wired connection 1"
```

A `fs01` és a munkaállomások DNS-e **az IPA-szerver** legyen (`192.168.10.10`), **ne** a router. A FreeIPA a DNS-t is adja, ezért a gépeknek azt kell kérdezniük.

**Mit kell tudni:** a `dns` beállítás a munkaállomásokon a későbbi `ipa-client-install` után automatikusan változik. Most csak előkészíted.

### F1.2 Időszinkron (nagyon fontos) [IPA] [FS] [KLIENS]

A Kerberos-hitelesítés csak akkor működik, ha a gépek órája legfeljebb 5 perccel tér el.

```bash
sudo dnf install -y chrony
sudo systemctl enable --now chronyd
chronyc tracking
```

Az IPA-szerver legyen a többi gép időforrása (ezt az IPA-telepítés után állítjuk be). Most csak ellenőrizd, hogy a `chronyd` fut.

### F1.3 Ellenőrzés F1 végén

```bash
hostname -f                 # ipa01.example.com
ping -c 2 192.168.10.1      # átjáró elérhető
chronyc tracking            # szinkronizált
```

---

## F2 – FreeIPA telepítése

**Hol:** [IPA] – az `ipa01` szerveren, parancssorban. Csak itt, más gépen nem.

### F2.1 Csomagok és tűzfal [IPA]

```bash
sudo dnf install -y freeipa-server freeipa-server-dns
sudo firewall-cmd --permanent --add-service={freeipa-ldap,freeipa-ldaps,dns,kerberos,kpasswd,http,https,ntp}
sudo firewall-cmd --reload
```

**Miért:** a tűzfal nélkül a kliensek nem érik el a szervert, és a telepítés később hibázik.

### F2.2 A telepítés [IPA]

```bash
sudo ipa-server-install --setup-dns \
  --realm=EXAMPLE.COM \
  --domain=example.com \
  --forwarder=192.168.10.1 \
  --no-ntp \
  --no-reverse
```

A parancs jelszót kér:
- **Directory Manager password:** az LDAP-motor rendszerjelszava. Írd le, és tedd borítékba. Ritkán kell, de ha elvész, a helyreállítás nehéz.
- **IPA admin password:** az `admin` fiók jelszava. Ezt csak a telepítés után használd, napi munkához nem.

**Megjegyzés:** a `--no-reverse` egyszerűsítés a kisebb lab-környezethez. Élesben érdemes a fordított DNS-zónát is beállítani.

**Időigény:** 5–15 perc.

### F2.3 Ellenőrzés [IPA]

```bash
kinit admin
ipa ping
ipa-healthcheck
```

Ha `ipa ping` választ ad, a szerver él. Az `ipa-healthcheck` jelzi, ha valami hiányzik.

**Gyakori hiba:** a `kinit admin` jelszó nem jó. Ilyenkor a telepítésnél megadott admin jelszót kell használni, nem a Directory Manager jelszót.

---

## F3 – IPA alapbeállítás, jelszópolitika, vészhelyzeti admin

**Hol:** [IPA] – a szerveren (parancssor) vagy a webes felületen (GUI). Mindkettő az IPA-t módosítja.

### F3.1 Jelszópolitika [IPA]

```bash
ipa pwpolicy-mod --minlength=12 --maxlife=90 --history=5 --maxfail=5 --lockouttime=600
```

**Jelentés:**
- minimum 12 karakter
- 90 naponta lejár
- az utolsó 5 jelszó nem használható újra
- 5 hibás próba után 10 perc zárolás

**GUI-ban:** **Policy → Password Policies → global_policy → Edit**.

### F3.2 Admin csoport szigorúbb jelszava [IPA]

```bash
ipa pwpolicy-add admins --minlength=16 --maxlife=60 --priority=1
```

### F3.3 A vészhelyzeti admin létrehozása [IPA]

```bash
ipa user-add breakglass-adm --first=Vesz --last=Admin --random
ipa group-add breakglass --desc="Vészhelyzeti admin – csak borítékolt jelszó"
ipa group-add-member breakglass --users=breakglass-adm
ipa group-add-member admins --users=breakglass-adm
ipa user-disable breakglass-adm
```

**Fontos:**
- A `--random` jelszót **a kimenetből azonnal** írd le, és borítékban add Varga Eszternek. Ne mentsd fájlba.
- A fiók **le van tiltva** (`user-disable`). Csak vészhelyzetben kapcsolod be (S5 forgatókönyv).
- A borítékot Varga Eszter zárja, nem Nagy Anna. Erről a döntésről F0.2-ben már beszéltünk.

### F3.4 Ellenőrzés [IPA]

```bash
ipa user-show breakglass-adm | grep -i "account disabled"
```

Kimenet: `Account disabled: True`.

---

## F4 – Csoportok

**Hol:** [IPA] – szerveren vagy GUI-n.

**Miért most:** a csoportok kellenek a felhasználókhoz (F5), a sudo-szabályokhoz (F15) és a fájlmappákhoz (F10). Ezért ez az első objektum-típus, amit létrehozol.

### F4.1 Csoportok létrehozása [IPA]

Mind **POSIX** típusú legyen (nincs `--nonposix`), mert a fájlmappák jogaihoz GID kell.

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

### F4.2 Ellenőrzés [IPA]

```bash
ipa group-find --all --raw | grep -E '^  cn:|gidnumber'
```

Minden csoportnak legyen `gidnumber` értéke. Ha nincs, a csoport non-POSIX lett, és törölni kell (`ipa group-del`), majd újra létrehozni.

**Tanulság:** a csoportok neve tartós döntés. Később átnevezni nehéz, ezért F0-ban már eldöntöttük.

---

## F5 – Felhasználók

**Hol:** [IPA].

**Miért most:** a felhasználók kellenek a fájlszerver-csatlakozáshoz (F6) és a munkaállomás-belépéshez (F7).

### F5.1 Egy felhasználó részletesen (példa: Nagy Anna) [IPA]

```bash
ipa user-add nagy.anna \
  --first=Anna --last=Nagy \
  --email=anna.nagy@example.com \
  --shell=/bin/bash \
  --random

ipa group-add-member dolgozok  --users=nagy.anna
ipa group-add-member vezetoseg --users=nagy.anna
ipa group-add-member admins    --users=nagy.anna
```

**Mit jelent a `--random`:** a rendszer véletlen jelszót generál és kiírja. **Azonnal add át személyesen**, és az első belépéskor kötelező a csere.

**Admin külön fiók:** Anna napi munkára `nagy.anna`-t használ, és **adminra** `nagy.anna-adm`-ot. Ez a fiók csak a rendszergazdai feladatokra való:

```bash
ipa user-add nagy.anna-adm \
  --first=Anna --last=Nagy-Admin \
  --shell=/bin/bash \
  --random
ipa group-add-member admins --users=nagy.anna-adm
```

Miért? Ha a napi fiókja megfertőződik (például egy phishing-levél), a rendszergazdai jogok nem vesznek el vele együtt. Ez az admin fiókok alapszabálya.

### F5.2 A többi kilenc felhasználó tömeges létrehozása [IPA]

Készíts egy `users.csv` fájlt a munkaállomáson (a fájl **nem** a szerveren legyen, hanem az admin gépen):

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

Feldolgozás (az `ipa01`-en, ha a fájl oda van másolva, vagy admin gépről, ha ott van a `kinit`):

```bash
tail -n +2 users.csv | while IFS=, read -r login ker vez email csop; do
  ipa user-add "$login" --first="$ker" --last="$vez" --email="$email" \
    --shell=/bin/bash --random
  for g in ${csop//;/ }; do
    ipa group-add-member "$g" --users="$login"
  done
done
```

**Figyelem:** a `--random` jelszavak a terminálban jelennek meg. **Ne** irányítsd fájlba, és ne másold chatbe vagy e-mailbe. Személyesen add át.

**Tanulság:** a tömeges művelet gyors, de a jelszavak kiadása lassú és figyelmet igényel. Ezt a lépést ne sietve végezd.

### F5.3 Ellenőrzés [IPA]

```bash
ipa user-find --sizelimit=0 | grep -c "User login"    # 11 (10 + admin) + breakglass
ipa group-show dolgozok | grep -i members
```

Ellenőrizd, hogy a `dolgozok` csoportban 10 név van (plusz az admin fiókok, ha bennük is szerepelnek).

### F5.4 Felhasználói azonosítók (uid, gid) feljegyzése [IPA]

A fájlszerveren később szükségünk lesz a számokra (uidNumber, gidNumber). Írd fel őket:

```bash
for u in nagy.anna varga.eszter szabo.mark papp.lilla; do
  echo -n "$u: "; ipa user-show "$u" --raw | awk '/uidnumber/{print $2}'
done
```

**Példa kimenet:** `nagy.anna: 1000`, `varga.eszter: 1001`… (a tényleges számok a rendszeren mások lehetnek). Ezeket a 9. fázisban használod.

---

## F6 – Fájlszerver csatlakozik az IPA-hoz

**Hol:** [FS] – a fájlszerveren. Plusz egy lépés [IPA]: a szolgáltatás (service) regisztrálása.

**Miért most:** a fájlszervernek is egy IPA-gépnek kell lennie, hogy a Kerberos-os NFS működjön (F11).

### F6.1 Csomagok telepítése [FS]

```bash
sudo dnf install -y ipa-client
```

### F6.2 Csatlakozás az IPA-hoz [FS]

```bash
sudo ipa-client-install --mkhomedir \
  --domain=example.com \
  --realm=EXAMPLE.COM \
  --server=ipa01.example.com \
  --principal=admin
```

A parancs az `admin` jelszót kéri. Sikeres futás után a gép az IPA-ban is megjelenik.

**Ellenőrzés:**

```bash
id nagy.anna          # megjelenik a uid és a csoportok
getent passwd nagy.anna
```

### F6.3 A fájlszerver hostja és a service [IPA]

A gép már létrejött a csatlakozáskor. Most add hozzá az NFS-szolgáltatást:

```bash
ipa service-add nfs/fs01.example.com
```

### F6.4 Kulcs letöltése a fájlszerverre [FS]

```bash
sudo ipa-getkeytab -s ipa01.example.com \
  -p nfs/fs01.example.com -k /etc/krb5.keytab
sudo klist -k /etc/krb5.keytab | grep nfs
```

Ha a kimenetben látszik `nfs/fs01.example.com`, a fájlszerver Kerberos-azonosítója kész.

### F6.5 Hostgroup előkészítése a fájlszervernek [IPA]

```bash
ipa hostgroup-add hg-servers --desc="Szerverek – ipa01, fs01"
ipa hostgroup-add-member hg-servers --hosts=fs01.example.com
ipa hostgroup-add-member hg-servers --hosts=ipa01.example.com
```

---

## F7 – Munkaállomások csatlakoznak

**Hol:** [KLIENS] – minden munkaállomáson külön, majd [IPA] a hostgroup-tagságnál.

**Sorrend:** előbb az igazgatói gép (`ws-nagy-anna`), mert az admin munkaállomás. Utána a többi.

### F7.1 Csatlakozás [KLIENS]

Minden munkaállomáson:

```bash
sudo dnf install -y ipa-client
sudo ipa-client-install --mkhomedir \
  --domain=example.com \
  --realm=EXAMPLE.COM \
  --server=ipa01.example.com \
  --principal=admin
```

**Példa munkaállomás:** `ws-varga-eszter` → a parancs ugyanaz, a gép neve adja a különbséget.

### F7.2 Ellenőrzés [KLIENS]

```bash
id varga.eszter             # látszik a felhasználó
sudo -l -U varga.eszter     # még nincs sudo-jog, ez várható
```

### F7.3 Hostgroup-tagság [IPA]

Miután a gép csatlakozott, az IPA-ban már látszik a hosztnév:

```bash
ipa hostgroup-add hg-workstations --desc="Munkaállomások"
ipa hostgroup-add-member hg-workstations --hosts={ws-nagy-anna.example.com,ws-varga-eszter.example.com,ws-szabo-mark.example.com,ws-toth-reka.example.com,ws-lakatos-dora.example.com,ws-kiss-bence.example.com,ws-molnar-adam.example.com,ws-papp-lilla.example.com,ws-horvath-zsolt.example.com}
ipa hostgroup-add hg-admin-workstations --desc="Admin munkaállomás – teljes sudo csak itt"
ipa hostgroup-add-member hg-admin-workstations --hosts=ws-nagy-anna.example.com
```

**Tanulság:** az igazgatói gép kettős szerepű: munkaállomás is és admin gép is. Ezért szerepel mindkét csoportban.

---

## F8 – Gépcsoportok feltöltése

**Hol:** [IPA].

Ez a fázis ellenőrzi, hogy minden gép megfelelő csoportban van.

```bash
ipa hostgroup-show hg-servers
ipa hostgroup-show hg-workstations
ipa hostgroup-show hg-admin-workstations
```

Mindhárom csoport megfelelő tagokat kell mutasson. Ha hiányzik egy gép, add hozzá.

---

## F9 – Fájlszerver: lemez, XFS, prjquota

**Hol:** [FS] – csak a fájlszerveren.

**Miért:** a kvótát XFS projekt-kvótával oldjuk meg (v3, 5. fejezet). Ehhez a fájlrendszernek már a csatolásakor tudnia kell róla.

### F9.1 Lemez előkészítése [FS]

Feltételezzük, hogy a `/dev/sdb` egy új, 1 TB-os lemez:

```bash
sudo parted /dev/sdb --script mklabel gpt mkpart primary xfs 0% 100%
sudo mkfs.xfs /dev/sdb1
sudo mkdir -p /srv/share
```

### F9.2 Csatolás kvótával [FS]

```bash
UUID=$(sudo blkid -s UUID -o value /dev/sdb1)
echo "UUID=$UUID /srv/share xfs defaults,prjquota 0 0" | sudo tee -a /etc/fstab
sudo mount -a
mount | grep /srv/share
```

**Látnod kell:** `prjquota` a kimenetben. Ha nincs, a kvóta nem működik.

### F9.3 Projekt-azonosítók és könyvtárak regisztrálása [FS]

Az azonosítók:

| Név (projid) | Azonosító | Könyvtár | Kvóta |
|---|---|---|---|
| `projects` | 900 | `/srv/share/projects` | 200 GB |
| `iroda-penzugy` | 202001 | `/srv/share/iroda/penzugy` | 30 GB |
| `iroda-ertekesites` | 202002 | `/srv/share/iroda/ertekesites` | 50 GB |
| `iroda-marketing` | 202003 | `/srv/share/iroda/marketing` | 50 GB |
| `iroda-ugyfelszolgalat` | 202004 | `/srv/share/iroda/ugyfelszolgalat` | 40 GB |
| `iroda-logisztika` | 202005 | `/srv/share/iroda/logisztika` | 20 GB |
| `iroda-vezetoseg` | 202006 | `/srv/share/iroda/vezetoseg` | 10 GB |
| `drive-<login>` | 100000 + uidNumber | `/srv/share/drive/<login>` | 15 GB |

**Megjegyzés:** a csoportmappák azonosítója (202001...) most egyszerű sorszám, nem a gidNumber. Ez a következetesség miatt jobb, mint a számolás.

A `/etc/projid` fájl:

```bash
sudo tee -a /etc/projid <<'EOF'
projects:900
iroda-penzugy:202001
iroda-ertekesites:202002
iroda-marketing:202003
iroda-ugyfelszolgalat:202004
iroda-logisztika:202005
iroda-vezetoseg:202006
EOF
```

A `drive-*` sorokat a 14. fázisban a script hozza létre.

Az `/etc/projects` fájl (azonosító → könyvtár):

```bash
sudo tee -a /etc/projects <<'EOF'
900:/srv/share/projects
202001:/srv/share/iroda/penzugy
202002:/srv/share/iroda/ertekesites
202003:/srv/share/iroda/marketing
202004:/srv/share/iroda/ugyfelszolgalat
202005:/srv/share/iroda/logisztika
202006:/srv/share/iroda/vezetoseg
EOF
```

---

## F10 – Könyvtárfa, jogok, kvóták

**Hol:** [FS].

**Miért most:** a csoportok (F4) és a fájlrendszer (F9) már készen áll.

### F10.1 Alapkönyvtárak [FS]

```bash
sudo mkdir -p /srv/share/{drive,projects,iroda}
```

### F10.2 /projects – közös mappa [FS]

Minden munkatárs írhat. A mappában az SGID és a default ACL biztosítja, hogy az új fájlok a csoportot kapják.

```bash
sudo chown root:dolgozok /srv/share/projects
sudo chmod 2770 /srv/share/projects
sudo setfacl -d -m g:dolgozok:rwx /srv/share/projects
sudo setfacl    -m g:dolgozok:rwx /srv/share/projects
sudo chmod +t /srv/share/projects              # csak a tulajdonos törölhet
sudo xfs_quota -x -c 'project -s projects' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=200g projects' /srv/share
```

**Mit jelent a `+t` (sticky bit):** mindenki írhat, de a fájlt csak a tulajdonosa törölheti. Ez a közös mappa védelme.

### F10.3 /iroda/<csoport> – csoportmappák [FS]

Egy-egy csoport, ugyanaz a séma. A példa a pénzügy:

```bash
sudo mkdir -p /srv/share/iroda/penzugy
sudo chown root:penzugy /srv/share/iroda/penzugy
sudo chmod 2770 /srv/share/iroda/penzugy
sudo setfacl -d -m g:penzugy:rwx /srv/share/iroda/penzugy
sudo setfacl    -m g:penzugy:rwx /srv/share/iroda/penzugy
sudo xfs_quota -x -c 'project -s iroda-penzugy' /srv/share
sudo xfs_quota -x -c 'limit -p bhard=30g iroda-penzugy' /srv/share
```

**Gyorsabbá tétel:** a többi csoport ugyanígy. Egy szkripttel:

```bash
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
```

### F10.4 /drive – a felhasználói mappák alapja [FS]

Csak a gyökér létrehozása. Az egyes mappákat a 14. fázis script hozza létre.

```bash
sudo chmod 0755 /srv/share/drive
```

### F10.5 Ellenőrzés [FS]

```bash
sudo xfs_quota -x -c 'report -p -h' /srv/share
ls -ld /srv/share/projects /srv/share/iroda/*
```

**Tanulság:** a `ls -ld` kimenetében látszik a jogosultság és a csoport. Ha nem egyezik a tervvel, javítsd most, ne később.

---

## F11 – NFS export, idmap, Kerberos

**Hol:** [FS].

### F11.1 /etc/exports [FS]

```bash
sudo tee /etc/exports <<'EOF'
/srv/share  *.example.com(rw,sec=krb5p,root_squash,fsid=0,no_subtree_check)
EOF
sudo exportfs -ra
sudo exportfs -v
```

**Mit jelent:**
- `sec=krb5p`: titkosított, Kerberos-hitelesített.
- `root_squash`: a kliens root-ja nem lesz root a szerveren.
- `fsid=0`: ez az NFSv4 gyökere. A kliensek így `fs01:/projects` alakban érik el.

### F11.2 Idmap domain [FS] és [KLIENS]

A szerveren és **minden** munkaállomáson ugyanazt a domaint kell megadni:

```bash
sudo tee /etc/idmapd.conf <<'EOF'
[General]
Domain = example.com
EOF
sudo systemctl restart nfs-idmapd
```

**Ha kimaradt egy gépen:** a fájlok tulajdonosa `nobody` lesz. Ez a leggyakoribb hiba. Ellenőrizd: `cat /etc/idmapd.conf` minden gépen.

### F11.3 Szolgáltatások [FS]

```bash
sudo dnf install -y nfs-utils gssproxy
sudo systemctl enable --now gssproxy nfs-server nfs-idmapd
```

### F11.4 Ellenőrzés [FS]

```bash
sudo systemctl status nfs-server gssproxy --no-pager
sudo klist -k /etc/krb5.keytab | grep nfs
```

---

## F12 – Automount térképek

**Hol:** [IPA] – a GUI-n (vagy `ipa automount*` parancsokkal).

**Miért:** a munkaállomások automatikusan csatolják a megosztásokat. A térképeket az IPA-ban tároljuk, hogy minden gép ugyanazt lássa.

### F12.1 Hely (location) [IPA]

GUI: **Network Services → Automount → Locations → Add** → Location: `default`.

Parancssor:

```bash
ipa automountlocation-add default
```

### F12.2 Térképek [IPA]

GUI: a `default` helyen **Maps → Add**:
- `auto.master`
- `auto.drive`
- `auto.iroda`

### F12.3 Kulcsok az auto.master-ben [IPA]

GUI: **auto.master → Keys → Add**:

| Key | Mount information |
|---|---|
| `/drive` | `auto.drive` |
| `/iroda` | `auto.iroda` |
| `/projects` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/projects` |

### F12.4 /drive térkép [IPA]

GUI: **auto.drive → Keys → Add**:

| Key | Mount information |
|---|---|
| `*` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/drive/&` |

### F12.5 /iroda térkép [IPA]

GUI: **auto.iroda → Keys → Add**:

| Key | Mount information |
|---|---|
| `*` | `-fstype=nfs4,rw,sec=krb5p fs01.example.com:/iroda/&` |

**Mit jelent a `&`:** a kulcs (például `penzugy`) behelyettesítődik. Így `/iroda/penzugy` → `fs01:/iroda/penzugy`.

### F12.6 Ellenőrzés [IPA]

```bash
ipa automountmap-show default auto.drive --raw
ipa automountkey-find default auto.drive --raw
```

---

## F13 – Kliens-tesztek

**Hol:** [KLIENS] (a tesztek), és [FS] (a szerveren ellenőrizd, hogy a fájl ott van).

**Miért most:** minden rendszer készen áll. Itt derül ki, működik-e a teljes lánc.

### F13.1 Egy munkaállomás tesztje [KLIENS]

Bejelentkezel a munkaállomásra egy dolgozóval (például `papp.lilla`), és terminálban:

```bash
sudo sss_cache -E
ls /drive                    # üres lehet, ez normális
cd /drive/$USER && pwd       # csatolja a saját mappát
echo "teszt $(date)" > proba.txt
ls -l
ls /projects
ls /iroda/ugyfelszolgalat    # csak az ügyfélszolgálati csoport látja
mount | grep -E 'drive|projects|iroda'
```

### F13.2 Szerver-ellenőrzés [FS]

A fájlszerveren keresd meg a fájlt:

```bash
sudo find /srv/share/drive -name proba.txt
```

**Ha nem található:** a `/drive/<login>` mappa még nem létezik (a 14. fázis következik), vagy a kliens nem a fájlszerveret érte el.

### F13.3 Jogosultsági teszt [KLIENS]

Egy másik dolgozóval (például `toth.reka`), a `/iroda/penzugy` mappát kellene elérnie. Ez **meg kell hogy bukjon**:

```bash
ls /iroda/penzugy
# várt eredmény: Permission denied
```

**Tanulság:** a jogosultság tesztelése pozitív és negatív irányban is kell. Csak azt ellenőrizni, hogy a jó embernek működik, kevés. Azt is kell, hogy a rossz embernek ne működjön.

---

## F14 – Mappa-automatizálás (cron)

**Hol:** [FS].

**Miért:** minden új felhasználónak automatikusan létre kell jönnie a `/drive/<login>` mappának és a kvótának. Kézzel ez hibás és lassú.

### F14.1 A script [FS]

Mentsd el: `/usr/local/sbin/drive-provision.sh`

```bash
#!/usr/bin/env bash
# drive-provision.sh – /drive mappa és 15 GB kvóta az IPA-felhasználókhoz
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

      [[ -d "$dir" ]] && continue

      echo "Új /drive mappa: $login (uid $uid, projekt $pid)"
      [[ "$DRY" == "--dry-run" ]] && continue

      mkdir -p "$dir"
      chown "$uid:$uid" "$dir"
      chmod 0700 "$dir"

      grep -q "^$name:" /etc/projid  || echo "$name:$pid" >> /etc/projid
      grep -q "^$pid:"  /etc/projects || echo "$pid:$dir"  >> /etc/projects

      xfs_quota -x -c "project -s $name" "$MOUNT"
      xfs_quota -x -c "limit -p bhard=$QUOTA $name" "$MOUNT"
    done
```

```bash
sudo chmod 0755 /usr/local/sbin/drive-provision.sh
```

**Figyelem:** a script a `kinit` jegyet kéri az `ipa` parancshoz. Ezért a `root` gépen legyen érvényes admin jegy, vagy használd a `host/` keytabot (ez haladó téma, a 16. fejezet hibaelhárítása említi).

### F14.2 Próbafutás [FS]

```bash
sudo /usr/local/sbin/drive-provision.sh --dry-run
```

**Várt kimenet:** tíz sor (`Új /drive mappa: nagy.anna (uid …)` stb.), de még nem hoz létre semmit.

### F14.3 Éles futtatás [FS]

```bash
sudo /usr/local/sbin/drive-provision.sh
sudo xfs_quota -x -c 'report -p -h' /srv/share | grep drive-
```

### F14.4 Cron [FS]

```bash
echo '0 2 * * * root /usr/local/sbin/drive-provision.sh >> /var/log/drive-provision.log 2>&1' \
  | sudo tee /etc/cron.d/drive-provision
```

Éjjel 2-kor fut, és minden újonnan létrejött felhasználónak mappát készít.

---

## F15 – Sudo-szabályok

**Hol:** [IPA].

**Miért most:** a csoportok, a gépek és a felhasználók már készen állnak.

**Egy kis cégben:** a dolgozóknak nincs szükségük sudo-ra. Csak az admin kap. Ez a legkisebb jog elve.

### F15.1 Parancscsoportok [IPA]

```bash
ipa sudocmdgroup-add cmd-pkg-tools --desc="Csomagkezelés"
ipa sudocmd-add /usr/bin/dnf
ipa sudocmd-add /usr/bin/rpm
ipa sudocmdgroup-add-member cmd-pkg-tools --sudocmds={/usr/bin/dnf,/usr/bin/rpm}
```

Ez a parancscsoport még nincs szabályhoz kötve. Az F15.3-ban az admin szabály `ALL`-t kap, de a csoport a későbbi bővítéshez jó.

### F15.2 Teljes admin szabály [IPA]

```bash
ipa sudorule-add sudo-admin-full \
  --desc="Teljes root – admin munkaállomás és szerverek – felülvizsgálat: 2027-06" \
  --hostcat=all --cmdcat=all
```

**Az `--hostcat=all` és `--cmdcat=all`** jelentik, hogy minden parancs minden gépen. Ezt szűkíteni kell:

```bash
ipa sudorule-mod sudo-admin-full --hostcat=
ipa sudorule-add-host sudo-admin-full --hostgroups=hg-servers
ipa sudorule-add-host sudo-admin-full --hostgroups=hg-admin-workstations
```

Felhasználók:

```bash
ipa sudorule-add-user sudo-admin-full --groups=admins
ipa sudorule-add-user sudo-admin-full --groups=breakglass
```

**Szabály:** a `!authenticate` opciót **ne** add ide. A jelszó az admin számára is véd.

### F15.3 Szabály tesztelése [KLIENS]

Admin munkaállomáson (`ws-nagy-anna`) egy admin fiókkal:

```bash
sudo -l
```

Várt kimenet: a `(root) ALL` sor.

Egy dolgozóval (például `papp.lilla`):

```bash
sudo -l -U papp.lilla
```

Várt kimenet: nincs sudo-jog. Ez a helyes.

**Tanulság:** az admin és a dolgozó közötti különbség a sudo-szabályból ered. Ha valaki a dolgozói munkaállomáson nem kap sudo-jogot, az nem hiba, hanem a tervezett működés.

---

## F16 – HBAC-szabályok, `allow_all` tiltása

**Hol:** [IPA].

**Figyelem:** az `allow_all` szabályt **csak akkor** tiltsd le, ha a többi szabály tesztelve van. Különben kizárhatod magad a gépekről.

### F16.1 Dolgozók belépése a saját munkaállomásukra [IPA]

```bash
ipa hbacrule-add hbac-dolgozok-ws --desc="Dolgozók belépése munkaállomásra"
ipa hbacrule-add-user hbac-dolgozok-ws --groups=dolgozok
ipa hbacrule-add-host hbac-dolgozok-ws --hostgroups=hg-workstations
ipa hbacrule-add-service hbac-dolgozok-ws --hbacsvcs=gdm-password --hbacsvcs=login
ipa hbacrule-enable hbac-dolgozok-ws
```

### F16.2 Admin belépése a szerverekre és az admin gépre [IPA]

```bash
ipa hbacrule-add hbac-admins-server --desc="Admin belépés szerverekre és admin gépre"
ipa hbacrule-add-user hbac-admins-server --groups=admins
ipa hbacrule-add-host hbac-admins-server --hostgroups=hg-servers
ipa hbacrule-add-host hbac-admins-server --hostgroups=hg-admin-workstations
ipa hbacrule-add-service hbac-admins-server --hbacsvcs=sshd --hbacsvcs=login --hbacsvcs=gdm-password
ipa hbacrule-enable hbac-admins-server
```

### F16.3 Teszt, mielőtt az `allow_all`-t kikapcsolod [IPA]

```bash
ipa hbactest --user=papp.lilla --host=ws-papp-lilla.example.com --service=gdm-password
ipa hbactest --user=papp.lilla --host=fs01.example.com --service=sshd
ipa hbactest --user=nagy.anna-adm --host=fs01.example.com --service=sshd
```

**Várt eredmények:**
- 1. parancs: **Access granted: True** (a saját gépén beléphet).
- 2. parancs: **Access granted: False** (szerverre nem léphet be).
- 3. parancs: **Access granted: True** (admin a szerverre).

### F16.4 `allow_all` tiltása [IPA]

Csak ha a három teszt rendben van:

```bash
ipa hbacrule-disable allow_all
```

### F16.5 Teszt az élesben [KLIENS]

Bejelentkezel egy dolgozóval a munkaállomásra. Ha sikerül, a szabály működik.

**Tanulság:** az `allow_all` kikapcsolása az egyik legkockázatosabb lépés. Mindig teszt után, mindig az utolsó lépésként.

---

## F17 – Mentés és visszaállítási próba

**Hol:** [FS] (a fájlok) és [IPA] (az IPA-adatbázis).

**Tanulság:** a mentés nem az, amit beállítasz, hanem az, amit vissza tudsz állítani. Ezért az utolsó lépés a próba.

### F17.1 Fájlok mentése [FS]

Külső USB-lemez, `/mnt/backup`:

```bash
sudo mkdir -p /mnt/backup
sudo mount /dev/sdc1 /mnt/backup          # a külső lemez
sudo rsync -aHAX --numeric-ids --delete /srv/share/ /mnt/backup/share/
```

**Mit jelentenek a kapcsolók:**
- `-a` archív módban másol (jogok, idők)
- `-H` hard linkeket megtartja
- `-A -X` ACL-eket és kiterjesztett attribútumokat tartja meg
- `--numeric-ids` a számokat tartja meg, így a névfeloldástól független
- `--delete` törli a célból a már nem létező fájlokat

### F17.2 IPA-mentés [IPA]

```bash
sudo ipa-backup
```

A mentés a `/var/lib/ipa/backup` alá kerül. Másold a külső lemezre:

```bash
sudo cp -a /var/lib/ipa/backup /mnt/backup/ipa-backup
```

**Figyelem:** az IPA-mentést **az IPA-szerveren** kell futtatni, és a külső lemezt a szerverhez kell kötni, vagy hálózaton át másolni.

### F17.3 Visszaállítási próba [FS]

Ez a legfontosabb lépés:

1. Törölj egy tesztfájlt a `/srv/share/projects`-ből (vagy hozz létre egyet, és másold a mentésbe).
2. Állítsd vissza a mentésből:

```bash
sudo cp -a /mnt/backup/share/projects/teszt.txt /srv/share/projects/
```

3. Ellenőrizd: `ls -l /srv/share/projects/teszt.txt`

**Tanulság:** a mentés nem bizonyos, amíg nem állítottál vissza belőle legalább egyetlen fájlt. Ezt havonta ismételd.

---

## F18 – Dokumentáció, átadás, vészhelyzeti boríték

**Hol:** minden. Ez nem gépi lépés, hanem szervezési.

### F18.1 Változtatási napló

Egy `CHANGELOG.md` a közös megosztásban, vagy a git-repó:

```
## 2026-12-24 – nagy.anna-adm
- Telepítés: ipa01 (FreeIPA), fs01 (fájlszerver)
- Csoportok: dolgozok, vezetoseg, admins, penzugy, ertekesites, marketing, ugyfelszolgalat, logisztika
- Felhasználók: 10 munkatárs + breakglass-adm (letiltva)
- Kvóták: /drive 15 GB/fő, /projects 200 GB, /iroda csoportonként
- Mentés: napi rsync, heti IPA-mentés
```

### F18.2 Konfiguráció-export git-be [FS]

```bash
sudo mkdir -p /root/fs-config
sudo cp /etc/exports /etc/projid /etc/projects /etc/idmapd.conf /root/fs-config/
sudo cp /usr/local/sbin/drive-provision.sh /root/fs-config/
cd /root/fs-config && sudo git init && sudo git add -A && sudo git commit -m "kezdeti beállítás – TICKET-001"
```

Az IPA-konfiguráció exportja:

```bash
ipa automountmap-find default --raw > /root/fs-config/automount.txt
ipa sudorule-find --all --raw > /root/fs-config/sudorules.txt
ipa hbacrule-find --all --raw > /root/fs-config/hbacrules.txt
```

### F18.3 Vészhelyzeti boríték (szervezési lépés)

**Tartalma:**
- `breakglass-adm` jelszava
- A Directory Manager jelszó
- Az IPA admin jelszava

**Hol:** zárt borítékban, Varga Eszternél. A boríték tartalmát és a kiadás dátumát kézzel jegyezd a borítékra. Egy példányt ne tartsd a rendszergazdánál.

**Szabály:** minden alkalommal, amikor a borítékot kinyitják, naplózni kell. Új jelszóval le kell cserélni, és új borítékot kell készíteni.

### F18.4 Átadás

A tananyag végén egy egyszerű kérdés: **Ki tud a rendszerről a rendszergazda nélkül?** Ha senki, a tervezés hiányos. Ez az átadás célja.

---

## 9. Üzemeltetési forgatókönyvek (S1–S6)

A következő forgatókönyvek a napi élet valós helyzetei. Mindegyiknél jelölve van, hol kell módosítani.

### S1 – Új munkatárs érkezik: Kertész Ádám (logisztika)

**Feladat:** Kertész Ádám a logisztikai csapatba érkezik. Login: `kertesz.adam`.

| Lépés | Hol | Mit |
|---|---|---|
| 1 | [IPA] | Felhasználó létrehozása, `dolgozok` és `logisztika` csoportba |
| 2 | [IPA] | Ha a gépe még nincs, munkaállomás regisztrálása (lásd F7) |
| 3 | [FS] | A cron éjjel létrehozza a `/drive/kertesz.adam` mappát. Sürgősen: kézzel futtasd a `drive-provision.sh` szkriptet. |
| 4 | [KLIENS] | Ádám első belépése: jelszócsere, majd `cd /drive/$USER` |
| 5 | [IPA] | Ticketben rögzítés |

**Kérdés:** a 3. lépés miért a fájlszerveren van, ha a felhasználó az IPA-ban jött létre? **Válasz:** az IPA a személyt ismeri, a fájlszerver a mappát készíti el az IPA alapján.

### S2 – Kilépő munkatárs: Horváth Zsolt

**Feladat:** Horváth Zsolt kilép. A logisztikai munkát Kertész Ádám veszi át.

| Lépés | Hol | Mit |
|---|---|---|
| 1 | [IPA] | `ipa user-disable horvath.zsolt` – még aznap |
| 2 | [IPA] | Csoporttagság feljegyzése a ticketbe |
| 3 | [FS] | Átadás: `sudo chown -R <kertesz.adam uid>:<kertesz.adam gid> /srv/share/drive/horvath.zsolt/...` (csak a munkafájlok, és csak jóváhagyás után) |
| 4 | [FS] | A kvóta lezárása: `xfs_quota -x -c 'limit -p bhard=0 drive-horvath.zsolt' /srv/share` |
| 5 | [FS] | Mentés a végleges archiválás előtt |
| 6 | [IPA] | 30 nap múlva törlés (vagy a `preserve` lehetőség) |

**Fontos:** a 3. lépésnél az átadandó fájlokat a vezetővel együtt kell kiválasztani. Nem a rendszergazda dönti el egyedül.

### S3 – Kvóta betelt: Szabó Márk

**Feladat:** Szabó Márk `/drive` mappája megtelt (15 GB).

| Lépés | Hol | Mit |
|---|---|---|
| 1 | [FS] | `sudo xfs_quota -x -c 'report -p -h' /srv/share \| grep drive-szabo` |
| 2 | [FS] | Döntés: nagy fájlok (videók, régi exportok) keresése: `sudo du -ah /srv/share/drive/szabo.mark \| sort -rh \| head -20` |
| 3 | [KLIENS] | Márk áthelyezi a nem-munka fájlokat, vagy a `/projects`-be |
| 4 | [FS] | Ha a kvóta emelés indokolt: `sudo xfs_quota -x -c 'limit -p bhard=20g drive-szabo.mark' /srv/share` |
| 5 | [IPA] | Nincs változás (a kvóta nem IPA-ban van!) |

**Tanulság:** a kvóta a fájlszerveren van, nem az IPA-ban. Sok kezdő itt téved: keresi a kvótát az IPA-ban, pedig ott nincs.

### S4 – Csoportváltás: Papp Lilla átkerül értékesítésre

**Feladat:** Papp Lilla az ügyfélszolgálatról az értékesítésre megy. Az ügyfélszolgálati mappához már nem fér hozzá, az értékesítésihez igen.

| Lépés | Hol | Mit |
|---|---|---|
| 1 | [IPA] | `ipa group-remove-member ugyfelszolgalat --users=papp.lilla` |
| 2 | [IPA] | `ipa group-add-member ertekesites --users=papp.lilla` |
| 3 | [KLIENS] | `sudo sss_cache -E` a munkaállomáson, majd `id papp.lilla` ellenőrzés |
| 4 | [FS] | **Nincs változás**, ha a mappák jogai helyesek |
| 5 | [FS] | Ha Lilla dolgozott az ügyfélszolgálati mappában, a fájljai ott maradnak. Ezt jóváhagyás után tudod átadni. |

**Tanulság:** a csoporttagság IPA-ban változik, a fájlok a fájlszerveren maradnak. Ezt a kettőt mindig külön kell kezelni.

### S5 – Vészhelyzet: Nagy Anna nem elérhető

**Feladat:** Nagy Anna rendszergazda nem érhető el (utazás, betegség, nincs internet). Egy sürgős sudo-művelet kell a fájlszerveren.

| Lépés | Hol | Mit |
|---|---|---|
| 1 | — | Varga Eszter kinyitja a borítékot, és átadja a `breakglass-adm` jelszót a sürgős művelet végrehajtójának |
| 2 | [IPA] | **Csak akkor**, ha ez szükséges: `ipa user-enable breakglass-adm` |
| 3 | [FS] | A művelet végrehajtása a `breakglass-adm` fiókkal |
| 4 | [IPA] | `ipa user-disable breakglass-adm` – azonnal, ahogy végeztél |
| 5 | [IPA] | Új jelszó generálása: `ipa passwd breakglass-adm` (vagy `ipa user-mod breakglass-adm --random`) |
| 6 | — | Új boríték készítése, a régi megsemmisítése, naplózás (dátum, ok, ki nyitotta) |

**Tanulság:** a vészhelyzeti fiók nem mindennapi eszköz. A nyitás naplózása és az utána következő jelszócsere a lényeg. Ha ezt kihagyod, a fiók veszélyes lesz.

### S6 – Negyedéves felülvizsgálat

| Lépés | Hol | Mit |
|---|---|---|
| 1 | [IPA] | `ipa group-show admins` – minden tag még tényleg admin-e? |
| 2 | [IPA] | `ipa sudorule-show sudo-admin-full` – az `ALL` jog még indokolt-e? |
| 3 | [IPA] | `ipa hbacrule-find --all` – minden szabály érvényes-e |
| 4 | [IPA] | `ipa user-find --disabled=TRUE` – a letiltottak listája |
| 5 | [FS] | `sudo xfs_quota -x -c 'report -p -h' /srv/share` – kvóták és kihasználtság |
| 6 | [FS] | Mentés visszaállítási próba (F17.3) |
| 7 | [IPA] | Vészhelyzeti boríték: a jelszó még érvényes-e, a boríték épen van-e |

---

## 10. Tanulságok összefoglalása

| Tanulság | Honnan jön | Mit tegyél |
|---|---|---|
| Egy ember nem lehet a teljes rendszer | F0.2 | Vészhelyzeti admin, borítékolt jelszó, másik őrző |
| A csoport adja a jogot, nem a felhasználó | F4, F10 | Mindig csoportot használj, és ne adj közvetlen jogot |
| A kvóta a fájlszerveren van | S3 | Kvóta-kérdéseket a fájlszerveren oldd meg |
| A csoporttagság IPA-ban, a fájl a szerveren | S4 | Mindkettőt külön ellenőrizd |
| Az `allow_all` utolsó lépés | F16 | Előbb teszt, utána tiltás |
| A mentés csak akkor létezik, ha visszaállítható | F17 | Havi visszaállítási próba |
| Az `idmap` domain minden gépen egyezzen | F11.2 | Minden kliensen ellenőrizd |
| A jelszó nem fájlban, hanem borítékban | F5.2, F18.3 | Személyes átadás, sosem e-mail |
| Jogosultságot pozitív és negatív irányban is tesztelni | F13.3 | Mindig két teszt |
| A dokumentáció a rendszer része | F18 | Változtatásnál napló |

---

## 11. Összesítő ellenőrzőlista (első éles napig)

- [ ] F0 kész: tervezés, döntések, vészhelyzeti admin kijelölve
- [ ] F1 kész: hosztnév, IP, DNS, időszinkron mind a három gépen
- [ ] F2 kész: `ipa ping` válaszol, `ipa-healthcheck` tiszta
- [ ] F3 kész: jelszópolitika, admin szabály, `breakglass-adm` letiltva
- [ ] F4 kész: minden csoport POSIX, `gidnumber` van
- [ ] F5 kész: 10 munkatárs + admin fiók, csoporttagságok ellenőrizve
- [ ] F6 kész: `fs01` az IPA-ban, `nfs/fs01` service és keytab
- [ ] F7 kész: minden munkaállomás csatlakozott, hostgroup-ban van
- [ ] F8 kész: hostgroup-ok ellenőrizve
- [ ] F9 kész: XFS prjquota, projid és projects fájlok
- [ ] F10 kész: `/projects` és `/iroda/*` jogai és kvótái
- [ ] F11 kész: exports, idmap mind gépen, nfs-server fut
- [ ] F12 kész: automount térképek az IPA-ban
- [ ] F13 kész: pozitív és negatív kliens-teszt
- [ ] F14 kész: `drive-provision.sh` fut, cron beállítva
- [ ] F15 kész: sudo csak az admin számára
- [ ] F16 kész: HBAC tesztek zöldek, `allow_all` tiltva
- [ ] F17 kész: mentés és visszaállítási próba sikeres
- [ ] F18 kész: napló, git-export, vészhelyzeti boríték

---

*Ez a tananyag élő dokumentum. Ha változik a cég, a dolgozók vagy a gépek, a példákat és a táblázatokat frissítsd, és növeld a verziószámot.*
