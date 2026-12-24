# FreeIPA – adminisztrátori kisokönyv

> Napi felhasználó-, jogosultság- és megosztáskezeléshez.
> Verzió: 1.0 · Utolsó frissítés: 2026-12-24
> Példanevek: domain `example.com`, szerver `ipa01.example.com`. Cseréld a sajátodra.

---

## 0. Alapelvek (olvasd el egyszer)

- **Csoportokon keresztül adj jogot, soha közvetlenül felhasználónak**, ha ez megoldható. Így a jogosultság egy helyen kezelhető.
- **Least privilege**: csak azt add, amire szükség van.
- **Ne a `admin` fiókot használd napi munkára.** Legyen saját admin fiókod (pl. `jkovacs-adm`), és a parancsokhoz `kinit` kell.
- **Minden változtatást dokumentálj** (ticket-szám, indok). Lásd a 9. fejezetet a verziókövetésről.
- A FreeIPA-ban a változtatások **azonnal replikálódnak** minden replikaszerverre. Egy hibás parancs is azonnal érvényesül, ezért gondolkodj, mielőtt Entert nyomsz.

---

## 1. Bejelentkezés és alapok

### 1.1 Kerberos jegy kérése

```bash
kinit jkovacs-adm
klist              # ellenőrzés: érvényes-e a jegy
kdestroy           # kijelentkezés a jegyből
```

A jegy alapból 24 óráig érvényes (a szerver szabályától függ). Lejárt jegy esetén a parancsok `Ticket expired` hibát adnak → `kinit` újra.

### 1.2 Web UI

`https://ipa01.example.com/ipa/ui` – a parancsok nagy része itt is elérhető, a Kerberos-jegy után SSO-val beléphetsz.

### 1.3 Súgó a parancsokhoz

```bash
ipa help user          # egy parancscsoport összes parancsa
ipa user-add --help    # egy konkrét parancs opciói
```

### 1.4 Általános szintaxis

Minden objektumra ugyanaz a minta:

| Művelet | Minta | Példa |
|---|---|---|
| Létrehozás | `ipa <objektum>-add` | `ipa user-add` |
| Módosítás | `ipa <objektum>-mod` | `ipa user-mod` |
| Megjelenítés | `ipa <objektum>-show` | `ipa user-show` |
| Keresés | `ipa <objektum>-find` | `ipa user-find` |
| Törlés | `ipa <objektum>-del` | `ipa user-del` |
| Tag hozzáadás | `ipa <objektum>-add-member` | `ipa group-add-member` |
| Tag eltávolítás | `ipa <objektum>-remove-member` | `ipa group-remove-member` |

---

## 2. Felhasználók kezelése

### 2.1 Új felhasználó

```bash
ipa user-add jkovacs \
  --first=János --last=Kovács \
  --email=janos.kovacs@example.com \
  --shell=/bin/bash \
  --random
```

- `--random`: véletlen jelszót generál, amit a felhasználónak továbbítasz. **Első belépéskor kötelező jelszócsere** lesz.
- Jelszó nélkül is létrehozható, de ilyenkor a fiók nem használható, amíg nincs jelszó.

### 2.2 Adatok megtekintése és keresése

```bash
ipa user-show jkovacs
ipa user-show jkovacs --all          # minden attribútum
ipa user-find kovacs                 # név/login alapján
ipa user-find --department=IT        # attribútum alapján
```

### 2.3 Módosítás

```bash
ipa user-mod jkovacs --title="Rendszergazda" --phone="+36 30 123 4567"
ipa user-mod jkovacs --shell=/bin/zsh
```

### 2.4 Jelszó

```bash
ipa passwd jkovacs            # admin reset, a felhasználónak új jelszó kell belépéskor
ipa user-mod jkovacs --random # új véletlen jelszó
```

Jelszó lejárat beállítása:

```bash
ipa user-mod jkovacs --password-expiration="2027-03-31 00:00:00Z"
```

### 2.5 Fiók letiltása / engedélyezése

Letiltás **ideiglenes** (pl. szabadság, gyanús aktivitás) esetén:

```bash
ipa user-disable jkovacs
ipa user-enable jkovacs
```

Letiltott fiók: nem tud belépni, de a csoporttagságai és a jogai megmaradnak. Kilépéskor **ne** töröld azonnal, előbb tiltsd le.

### 2.6 Zárolás feloldása (túl sok hibás jelszó)

```bash
ipa user-status jkovacs       # zárolt-e, hány hibás próba volt
ipa user-unlock jkovacs
```

### 2.7 Törlés és visszaállítás

```bash
ipa user-del jkovacs --preserve   # "preserved" állapotba kerül, visszaállítható
ipa user-undel jkovacs            # visszaállítás
ipa user-del jkovacs              # végleges törlés – csak akkor, ha biztos vagy benne
```

**Kilépő munkatárs checklist:**
1. `ipa user-disable <login>`
2. Csoporttagságok felmérése: `ipa user-show <login> --all | grep -i memberof`
3. Sudo/HBAC/megosztási jogok ellenőrzése (lásd később)
4. Kulcsok, tanúsítványok visszavonása, ha volt
5. `ipa user-del <login> --preserve` (kb. 30 nap után véglegesen törölhető)

---

## 3. Csoportok kezelése

### 3.1 Csoport létrehozása

```bash
ipa group-add devops --desc="DevOps csapat"
ipa group-add vpn-users --desc="VPN-hozzáférés" --nonposix
```

- **POSIX csoport** (alapértelmezett): van GID-je, Linux fájlrendszer-jogokhoz használható.
- **nonposix csoport**: nincs GID, csak szervezési vagy szabály-alapú célra (pl. sudo, HBAC).

### 3.2 Tagok kezelése

```bash
ipa group-add-member devops --users=jkovacs,pnagy
ipa group-remove-member devops --users=pnagy
ipa group-show devops
```

### 3.3 Csoport-beágyazás (nested group)

```bash
ipa group-add-member admins --groups=devops
```

A `devops` tagjai így megkapják az `admins` csoport jogait is. Figyelj a körkörös beágyazásra (A ∈ B ∈ A), a FreeIPA ezt nem engedi, de a tervezés legyen tiszta.

### 3.4 Hasznos lekérdezések

```bash
ipa group-find devops              # csoport keresése
ipa user-show jkovacs --all | grep -i memberof   # kinek milyen csoportjai vannak
```

---

## 4. Hostok és hostcsoportok

Sudo- és HBAC-szabályokhoz a gépeket hostcsoportokba érdemes szervezni (pl. `web`, `db`, `nfs`).

```bash
ipa host-add web01.example.com
ipa hostgroup-add webservers --desc="Webszerverek"
ipa hostgroup-add-member webservers --hosts=web01.example.com,web02.example.com
ipa hostgroup-show webservers
```

Kliens gépet az IPA-ba az `ipa-client-install` paranccsal kell regisztrálni, ez nem napi admin feladat.

---

## 5. Root-jogok: sudo szabályok

Ez a leggyakoribb napi feladat. A FreeIPA a sudo-szabályokat központilag kezeli, és az SSSD húzza le a kliensekre.

### 5.1 Parancsok és parancscsoportok

Ha egy parancsot szabályba akarsz tenni, előbb vedd fel:

```bash
ipa sudocmd-add /usr/bin/systemctl --desc="Szolgáltatáskezelés"
ipa sudocmd-add /usr/bin/journalctl
ipa sudocmdgroup-add service-tools --desc="Szolgáltatás-eszközök"
ipa sudocmdgroup-add-member service-tools --sudocmds=/usr/bin/systemctl,/usr/bin/journalctl
```

### 5.2 Sudo-szabály létrehozása

```bash
ipa sudorule-add webops-service \
  --desc="Webops: szolgáltatás-kezelés a webszervereken" \
  --hostcat=all
```

Hostok megadása (a `--hostcat=all` helyett):

```bash
ipa sudorule-mod webops-service --hostcat=  # ürítés, majd:
ipa sudorule-add-host webops-service --hostgroups=webservers
```

Felhasználók és csoportok:

```bash
ipa sudorule-add-user webops-service --groups=webops
```

Parancsok:

```bash
ipa sudorule-add-allow-command webops-service --sudocmdgroups=service-tools
```

Futtatás mely userként (alap: root):

```bash
ipa sudorule-mod webops-service --runasuser=root
```

### 5.3 Jelszó nélküli sudo (NOPASSWD) – óvatosan

```bash
ipa sudorule-add-option webops-service --sudooption='!authenticate'
```

Csak olyan szabálynál használd, ahol tényleg indokolt (pl. automatizált szolgáltatás). Teljes root-hoz ne.

### 5.4 Teljes root-jog (csak nagyon szűk körnek)

```bash
ipa sudorule-add sudo-admins --hostcat=all --cmdcat=all --desc="Teljes root – minimális létszám"
ipa sudorule-add-user sudo-admins --groups=admins
```

Ezt a szabályt évente felül kell vizsgálni.

### 5.5 Szabály ellenőrzése

Szerveren (kliensen) egy felhasználóra:

```bash
sudo -l -U jkovacs        # milyen sudo-jogai vannak
```

Ha nem frissül azonnal: a SSSD cache miatt legfeljebb pár perc késés lehet.

```bash
sudo sss_cache -E         # cache ürítése a kliensen
```

### 5.6 Szabály engedélyezése, tiltása

```bash
ipa sudorule-disable webops-service
ipa sudorule-enable webops-service
```

---

## 6. Hozzáférési szabályok: HBAC (ki léphet be hova)

A sudo a **mit tehet** kérdésre válaszol. A HBAC (Host-Based Access Control) a **ki, melyik gépre, milyen szolgáltatással** léphet be.

> Figyelem: alapból van egy `allow_all` szabály, ami mindent enged. Éles környezetben **tiltsd le**, és csak explicit szabályokat használj.

```bash
ipa hbacrule-disable allow_all
```

Új szabály:

```bash
ipa hbacrule-add webops-ssh --desc="Webops SSH a webszervereken"
ipa hbacrule-add-user webops-ssh --groups=webops
ipa hbacrule-add-host webops-ssh --hostgroups=webservers
ipa hbacrule-add-service webops-ssh --hbacsvcs=sshd
ipa hbacrule-enable webops-ssh
```

Tesztelés, mielőtt élesben kipróbálnád:

```bash
ipa hbactest --user=jkovacs --host=web01.example.com --service=sshd
```

Eredmény: `Access granted: True/False`.

---

## 7. Megosztások (fájlmegosztás, automount, NFS)

A FreeIPA nem ír NFS-exportot, az a fájlszerveren történik. Az IPA-ban az **automount térkép** és a **jogosultság** kezelhető.

### 7.1 Automount helyek és térképek

```bash
ipa automountlocation-add default
ipa automountmap-add default auto.home
ipa automountkey-add default auto.home --key=projects \
  --info="-rw,hard,intr,sec=krb5 nfs01.example.com:/export/projects"
```

Kliens oldalon az `autofs` és az SSSD automatikusan átveszi, a `/projects` elérhető lesz (a konfigurációtól függően).

### 7.2 NFS-hozzáférés gépekre (netgroup)

```bash
ipa netgroup-add nfs-clients --desc="NFS-klienscsoport"
ipa netgroup-add-member nfs-clients --hostgroups=webservers
```

A fájlszerver exportja így hivatkozhat rá: `@nfs-clients`.

### 7.3 Jogosultság a fájlokon: csoportok alapján

A fájlszinten az IPA-csoportok POSIX GID-jai érvényesek. A fájlszerveren:

```bash
chgrp -R devops /export/projects
chmod -R 2770 /export/projects   # SGID: az új fájlok is a csoporthoz tartoznak
```

Ha a csoport tagját kiveszed az IPA-ban, a hozzáférése az SSSD-n keresztül azonnal (vagy a cache lejárta után) megszűnik.

### 7.4 SMB/Samba

Ha Samba-t használsz az IPA-val, a `ipa-adtrust-install` futtatása és a trust-beállítás külön projekt. Napi szinten a csoportokat ugyanúgy kezeld, mint fent.

---

## 8. Jelszópolitika és biztonság

```bash
ipa pwpolicy-show                           # globális szabály
ipa pwpolicy-mod --minlength=12 --maxlife=90 --history=5 --maxfail=5 --lockouttime=600
```

Csoport-specifikus szabály (pl. adminoknak szigorúbb):

```bash
ipa pwpolicy-add admins --minlength=16 --maxlife=60 --priority=1
```

Hasznos ellenőrzések:

```bash
ipa user-find --locked=TRUE                 # zárolt fiókok
ipa user-find --disabled=TRUE               # letiltott fiókok
ipa-healthcheck                             # szerver állapot (a host-on futtatva)
```

---

## 9. Verziókövetés és dokumentálás

A FreeIPA konfiguráció nincs fájlokban, ezért az állapotát rendszeresen **exportáld és git-ben tartsd**.

Export egy szkripttel (pl. `ipa-export.sh`):

```bash
#!/usr/bin/env bash
set -euo pipefail
OUT="ipa-export/$(date +%F)"
mkdir -p "$OUT"

ipa user-find --all --raw       > "$OUT/users.txt"
ipa group-find --all --raw      > "$OUT/groups.txt"
ipa hostgroup-find --all --raw  > "$OUT/hostgroups.txt"
ipa sudorule-find --all --raw   > "$OUT/sudorules.txt"
ipa hbacrule-find --all --raw   > "$OUT/hbacrules.txt"
ipa pwpolicy-show --all --raw   > "$OUT/pwpolicy.txt"
```

Ezt cron-ban, naponta vagy hetente futtasd, és a kimenetet commitold:

```bash
git add ipa-export && git commit -m "IPA snapshot $(date +%F)"
```

Így a `git diff` megmutatja, ki mikor mit változtatott (a parancs nem mutatja a végrehajtót, ezért a ticket-számot a commit üzenetbe írd).

**Változtatási napló sablon** (tegyél a repo gyökerébe `CHANGELOG.md`-be):

```
## 2026-12-24 – jkovacs-adm
- Új csoport: devops (TICKET-123)
- sudo: webops-service hozzáadva web hostcsoportra (TICKET-124)
```

---

## 10. Gyakori műveletek gyorsreferencia

| Feladat | Parancs |
|---|---|
| Új user | `ipa user-add <login> --first=.. --last=.. --random` |
| Jelszó reset | `ipa passwd <login>` |
| Kilépő user letiltása | `ipa user-disable <login>` |
| Zárolás feloldása | `ipa user-unlock <login>` |
| User csoportjai | `ipa user-show <login> --all \| grep -i memberof` |
| Tag hozzáadása csoporthoz | `ipa group-add-member <csoport> --users=<login>` |
| Sudo-jog ellenőrzés kliensen | `sudo -l -U <login>` |
| HBAC teszt | `ipa hbactest --user=<login> --host=<host> --service=sshd` |
| Cache ürítés kliensen | `sudo sss_cache -E` |
| Szerver állapot | `ipa-healthcheck` |

---

## 11. Hibaelhárítás

| Tünet | Valószínű ok | Megoldás |
|---|---|---|
| `Ticket expired` | Lejárt Kerberos-jegy | `kinit <admin-login>` |
| User nem tud belépni, pedig jó a jelszó | Zárolás vagy lejárt jelszó | `ipa user-status`, `ipa user-unlock` |
| Új sudo-jog nem él | SSSD cache | `sudo sss_cache -E`, majd `sudo -l -U <login>` |
| `hbactest` szerint tiltva | HBAC szabály hiányzik vagy le van tiltva | `ipa hbacrule-find`, `ipa hbacrule-enable` |
| Host nem látja a csoportot | Replikáció vagy SSSD késés | `ipa-healthcheck`, SSSD újraindítás |
| Megosztás nem elérhető csoporttagnak | Friss tagság még nem él / fájl-jogosultság | `id <login>` a szerveren, `ls -ln` a megosztáson |

---

## 12. Napi checklist (adminoknak)

- [ ] Kérések feldolgozása ticketben, indokkal
- [ ] Új userek: létrehozás, csoport, szükség szerinti sudo/HBAC
- [ ] Kilépők: letiltás és jogvisszavonás a checklist szerint
- [ ] Zárolt fiókok átnézése
- [ ] Változtatások naplózása (CHANGELOG + git commit)
- [ ] Heti: `ipa-healthcheck`, export és git commit
- [ ] Negyedéves: sudo- és HBAC-szabályok felülvizsgálata, adminok listájának ellenőrzése

---

*Ez a dokumentum élő anyag. Változtatás esetén növeld a verziószámot és írd be a dátumot a fejlécbe.*
