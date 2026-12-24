#!/usr/bin/env bash
# =============================================================================
# ubuntu-btrfs-install.sh
# -----------------------------------------------------------------------------
# Cél: üres (vagy teljesen felülírandó) lemezről reprodukálható Ubuntu telepítés
# btrfs gyökérrel, snapshot-barát subvolume-elrendezéssel (Snapper + grub-btrfs).
#
# Futtatás élő Ubuntu USB-ről, UEFI módban, root jogosultsággal:
#
#   sudo ./ubuntu-btrfs-install.sh --disk /dev/sda --hostname gep --user anna --check-only   # csak ellenőrzés
#   sudo ./ubuntu-btrfs-install.sh --disk /dev/sda --hostname gep --user anna               # telepítés
#   sudo ./ubuntu-btrfs-install.sh --disk /dev/sda --hostname gep --user anna --resume      # megszakadt futás folytatása
#
# Tervezési elvek:
#   * Fail-fast: minden lépés előtt ellenőrzés; hibánál azonnal leáll.
#   * Biztonság: a törlés előtt több független védelem (lásd preflight()).
#   * Idempotencia: a kész lépések állapotot jelölnek; --resume-mal folytatható.
#   * Reprodukálhatóság: minden paraméter kapcsoló vagy változó, nincs kézi lépés.
#   * Önellenőrzés: a végén automatikus ellenőrző kör; csak hibátlan telepítés
#     esetén mondja, hogy kész.
#
# Kilépési kódok: 0 = siker, 1 = hiba vagy megszakítás.
# =============================================================================

set -Eeuo pipefail
IFS=$'\n\t'

# ----------------------------------------------------------------------------
# Konstansok és alapértékek
# ----------------------------------------------------------------------------
readonly MIRROR="http://archive.ubuntu.com/ubuntu"
readonly TARGET="/mnt/root"                  # a célrendszer gyökere a live-on
readonly STATE_DIR="/run/ubinstall"          # kész lépések jelölői
readonly LOGFILE="/var/log/ubinstall-$(date +%Y%m%d-%H%M%S).log"
readonly BTRFS_OPTS="noatime,compress=zstd:1,space_cache=v2,discard=async"

# Subvolume:mountpoint párok. A @ a gyökér, a többi a snapshot- és adatlevált.
# Sorrend: a szülő mountpoint mindig a gyerek előtt.
readonly -a SUBVOLS=(
  "@:/"
  "@home:/home"
  "@snapshots:/.snapshots"   # Snapper-konfiguráció után mountolódik (lásd configure.sh)
  "@var_log:/var/log"
  "@var_cache:/var/cache"
  "@var_tmp:/var/tmp"
  "@tmp:/tmp"
  "@swap:/swap"              # swapfile-nak, nocow
)

# Alapértékek (kapcsolóval felülírható)
DISK=""
INST_HOST=""
INST_USER=""
INST_RELEASE="noble"
INST_TZ="Europe/Budapest"
INST_LOCALE="hu_HU.UTF-8"
SWAP_GB=4
ASSUME_YES=0
RESUME=0
CHECK_ONLY=0
FAILS=0

# Partíciók nevei (init_paths() állítja be)
P_EFI=""
P_BOOT=""
P_ROOT=""

# ----------------------------------------------------------------------------
# Naplózás és hibakezelés
# ----------------------------------------------------------------------------
log()  { printf '[%s] %s\n' "$(date +%T)" "$*" | tee -a "$LOGFILE"; }
ok()   { log "  [OK]    $*"; }
bad()  { log "  [HIBA]  $*"; FAILS=$((FAILS + 1)); }
die()  { log "HIBA: $*"; exit 1; }

on_error() {
  log "VÁRATLAN HIBA a(z) $1. sorban, parancs: $2"
  log "Részletek: $LOGFILE"
}
trap 'on_error $LINENO "$BASH_COMMAND"' ERR

# Kilépéskor mindig leválasztjuk a célt, siker vagy hiba esetén is.
unmount_all() {
  sync
  for d in run sys proc dev/pts dev; do
    umount -R "$TARGET/$d" 2>/dev/null || true
  done
  umount -R "$TARGET" 2>/dev/null || true
}
trap unmount_all EXIT

# ----------------------------------------------------------------------------
# Segédek
# ----------------------------------------------------------------------------
usage() {
  cat <<EOF
Használat: $0 --disk /dev/XXX --hostname NÉV --user FELHASZNÁLÓ [kapcsolók]

Kötelező:
  --disk DEV          Célemez (pl. /dev/sda, /dev/nvme0n1). A lemez TELJESEN törlődik.
  --hostname NÉV      Gépnév.
  --user NÉV          Első (sudo-s) felhasználó.

Opcionális:
  --release NÉV       Ubuntu kiadás (alap: $INST_RELEASE)
  --tz ZÓNA           Időzóna (alap: $INST_TZ)
  --locale LOCALE     Alap locale (alap: $INST_LOCALE)
  --swap-gb N         Swapfile mérete GB-ban (alap: $SWAP_GB)
  --yes               Nincs megerősítés (automatizáláshoz; óvatosan!)
                      Jelszót ilyenkor az INST_PASSWORD környezeti változóból veszi.
  --resume            Megszakadt futás folytatása a kész lépések kihagyásával
  --check-only        Csak az előellenőrzések; semmit nem ír
  -h, --help          Ez a súgó
EOF
  exit "${1:-0}"
}

parse_args() {
  while (( $# )); do
    case "$1" in
      --disk)       DISK=${2:?"--disk után eszköz kell"};       shift 2 ;;
      --hostname)   INST_HOST=${2:?"--hostname után név kell"}; shift 2 ;;
      --user)       INST_USER=${2:?"--user után név kell"};     shift 2 ;;
      --release)    INST_RELEASE=${2:?};                        shift 2 ;;
      --tz)         INST_TZ=${2:?};                             shift 2 ;;
      --locale)     INST_LOCALE=${2:?};                         shift 2 ;;
      --swap-gb)    SWAP_GB=${2:?};                             shift 2 ;;
      --yes)        ASSUME_YES=1;                               shift   ;;
      --resume)     RESUME=1;                                   shift   ;;
      --check-only) CHECK_ONLY=1;                               shift   ;;
      -h|--help)    usage 0 ;;
      *) echo "Ismeretlen kapcsoló: $1" >&2; usage 1 ;;
    esac
  done

  [[ -n $DISK && -n $INST_HOST && -n $INST_USER ]] || usage 1

  # Bemenetek validálása, mielőtt bármi történne
  [[ $INST_HOST =~ ^[a-z0-9][a-z0-9-]{0,62}$ ]] \
    || die "érvénytelen gépnév: $INST_HOST"
  [[ $INST_USER =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] \
    || die "érvénytelen felhasználónév: $INST_USER"
  [[ $SWAP_GB =~ ^[1-9][0-9]*$ ]] \
    || die "a --swap-gb pozitív egész legyen"
}

# A partíciónevek: /dev/sda1, de /dev/nvme0n1p1 (ha a név számra végződik).
part() {
  local n=$1
  if [[ $DISK =~ [0-9]$ ]]; then
    printf '%sp%s' "$DISK" "$n"
  else
    printf '%s%s' "$DISK" "$n"
  fi
}

init_paths() {
  P_EFI=$(part 1)
  P_BOOT=$(part 2)
  P_ROOT=$(part 3)
}

check_root() {
  [[ $EUID -eq 0 ]] || die "root jogosultság szükséges (sudo)."
}

# Egy lépés állapotának kezelése: a kész lépések jelölőfájlt kapnak.
stage_done() { [[ -f "$STATE_DIR/$1.done" ]]; }
stage_mark() { mkdir -p "$STATE_DIR"; touch "$STATE_DIR/$1.done"; ok "kész: $1"; }

run_stage() {
  local name=$1 fn=$2
  if (( RESUME )) && stage_done "$name"; then
    log "kihagyva (már kész): $name"
    return 0
  fi
  log "▶ $name"
  "$fn"
  stage_mark "$name"
}

# Csak akkor mountol, ha még nincs mountolva: a folytatás így biztonságos.
mount_once() {
  local src=$1 dst=$2
  shift 2
  mkdir -p "$dst"
  mountpoint -q "$dst" || mount "$@" "$src" "$dst"
}

# ----------------------------------------------------------------------------
# 1. Előellenőrzések (semmit nem ír)
# ----------------------------------------------------------------------------
preflight() {
  log "Előellenőrzések..."

  # Környezet
  [[ -d /sys/firmware/efi ]] \
    || die "nincs UEFI mód (BIOS). Ez a szkript UEFI-re készült."

  # Célemez: létezik, teljes lemez, elég nagy
  [[ -b $DISK ]] || die "$DISK nem blokkeszköz."
  [[ $(lsblk -dno TYPE "$DISK") == disk ]] || die "$DISK nem teljes lemez (partíció?)."
  local size
  size=$(lsblk -bdno SIZE "$DISK")
  (( size >= 20 * 1024**3 )) || die "a lemez kisebb 20 GiB-nál."
  ok "célemez: $DISK ($(lsblk -dno SIZE "$DISK"))"

  # Mountolt partíció a célon: tilos
  if lsblk -nro MOUNTPOINT "$DISK" | grep -q .; then
    die "a $DISK valamely partíciója mountolva van; előbb válaszd le."
  fi

  # A live-USB lemeze sosem lehet a cél
  local m src parent
  for m in /cdrom /run/initramfs/live /run/live/medium; do
    src=$(findmnt -rno SOURCE "$m" 2>/dev/null | head -n1 || true)
    [[ -n $src ]] || continue
    parent=$(lsblk -no PKNAME "$src" 2>/dev/null | head -n1 || true)
    [[ -n $parent ]] || parent=${src#/dev/}
    if [[ "/dev/$parent" == "$DISK" ]]; then
      die "a $DISK a live-rendszer adathordozója; nem törölhető."
    fi
  done
  ok "a célemez nem a live-rendszer adathordozója"

  # Hálózat: a debootstrap és az apt igényli
  getent hosts archive.ubuntu.com >/dev/null \
    || die "nincs hálózat vagy DNS (archive.ubuntu.com nem oldható fel)."
  ok "hálózat rendben"

  # Előkészített célkönyvtár: nem lehet valami már mountolva rajta
  if mountpoint -q "$TARGET"; then
    log "  [INFO]  $TARGET már mountolva van (folytatás); a mountok újrahasznosulnak."
  fi
}

# ----------------------------------------------------------------------------
# 2. Megerősítés: a lemez nevének begépelése
# ----------------------------------------------------------------------------
confirm() {
  log "FIGYELEM: a $DISK lemez minden adata véglegesen törlődik:"
  lsblk -o NAME,SIZE,MODEL,FSTYPE,MOUNTPOINT "$DISK" | tee -a "$LOGFILE"

  if (( ASSUME_YES )); then
    log "--yes: megerősítés kihagyva"
    return 0
  fi

  local ans
  read -rp "Írd be a lemez nevét ('$DISK') a folytatáshoz: " ans
  [[ $ans == "$DISK" ]] || die "megszakítva a felhasználó által."
}

# ----------------------------------------------------------------------------
# 3. Eszközök a live-környezetben
# ----------------------------------------------------------------------------
install_host_tools() {
  apt-get update -q
  apt-get install -y -q gdisk parted dosfstools e2fsprogs btrfs-progs debootstrap

  local t
  for t in sgdisk partprobe wipefs mkfs.fat mkfs.ext4 mkfs.btrfs btrfs \
           blkid debootstrap chroot findmnt lsblk udevadm; do
    command -v "$t" >/dev/null || die "hiányzó eszköz: $t"
  done
}

# ----------------------------------------------------------------------------
# 4. Partícionálás (GPT): EFI 512 MiB | /boot 2 GiB | gyökér (a többi)
# ----------------------------------------------------------------------------
partition_disk() {
  log "Lemez törlése és GPT létrehozása..."
  wipefs -a "$DISK" >/dev/null
  sgdisk --zap-all "$DISK" >/dev/null

  sgdisk -n1:1MiB:+512MiB -t1:ef00 -c1:EFI  "$DISK"
  sgdisk -n2:0:+2GiB      -t2:8300 -c2:BOOT "$DISK"
  sgdisk -n3:0:0          -t3:8300 -c3:ROOT "$DISK"

  partprobe "$DISK"
  udevadm settle

  local p
  for p in "$P_EFI" "$P_BOOT" "$P_ROOT"; do
    [[ -b $p ]] || die "a várt partíció nem jött létre: $p"
  done
  ok "partíciók: $P_EFI | $P_BOOT | $P_ROOT"
}

# ----------------------------------------------------------------------------
# 5. Formázás
# ----------------------------------------------------------------------------
format_fs() {
  mkfs.fat -F32 -n EFI "$P_EFI"
  mkfs.ext4 -q -L boot "$P_BOOT"
  mkfs.btrfs -q -f -L ubuntu "$P_ROOT"
  udevadm settle
}

# ----------------------------------------------------------------------------
# 6. Btrfs subvolume-ok létrehozása a top-level (subvolid=5) alatt
# ----------------------------------------------------------------------------
create_subvols() {
  local top=/mnt/btrfs-top sv
  mkdir -p "$top"
  mount -o subvolid=5 "$P_ROOT" "$top"

  local entry
  for entry in "${SUBVOLS[@]}"; do
    sv=${entry%%:*}
    if [[ ! -e $top/$sv ]]; then
      btrfs subvolume create "$top/$sv" >/dev/null
    fi
  done

  # A swapfile-hoz a CoW kikapcsolása kötelező (a btrfs swapfile ezt várja).
  chattr +C "$top/@swap"

  umount "$top"
  rmdir "$top"
  ok "subvolume-ok létrehozva: ${#SUBVOLS[@]} db"
}

# ----------------------------------------------------------------------------
# 7. Subvolume-ok mountolása a célra (@snapshots szándékosan kimarad)
# ----------------------------------------------------------------------------
mount_target() {
  # A gyökér első, utána a többi, rendezett sorrendben.
  mount_once "$P_ROOT" "$TARGET" -o "subvol=@,$BTRFS_OPTS"

  local entry sv mp
  for entry in "${SUBVOLS[@]}"; do
    sv=${entry%%:*}
    mp=${entry#*:}
    # @: már mountolva van.
    # @snapshots: a Snapper-konfiguráció után kerül a helyére (configure.sh),
    # mert a Snapper saját .snapshots könyvtárat hozna létre.
    if [[ $sv == "@" || $sv == "@snapshots" ]]; then
      continue
    fi
    mount_once "$P_ROOT" "$TARGET$mp" -o "subvol=$sv,$BTRFS_OPTS"
  done

  mount_once "$P_BOOT" "$TARGET/boot"
  mount_once "$P_EFI"  "$TARGET/boot/efi"
  ok "célrendszer mountolva: $TARGET"
}

# ----------------------------------------------------------------------------
# 8. Alaprendszer telepítése (debootstrap)
# ----------------------------------------------------------------------------
bootstrap_base() {
  if [[ -x $TARGET/usr/bin/apt-get ]]; then
    log "az alaprendszer már telepítve van, kihagyva"
    return 0
  fi
  debootstrap --arch=amd64 --variant=minbase \
    --components=main,restricted,universe,multiverse \
    "$INST_RELEASE" "$TARGET" "$MIRROR"
}

# ----------------------------------------------------------------------------
# 9. Swapfile a @swap subvolume-ban
# ----------------------------------------------------------------------------
create_swapfile() {
  local f="$TARGET/swap/swapfile"
  if [[ -f $f ]]; then
    log "a swapfile már létezik, kihagyva"
    return 0
  fi

  # Újabb btrfs-progs tudja natívan; régebbi esetén dd + mkswap a fallback.
  if btrfs filesystem mkswapfile --help >/dev/null 2>&1; then
    btrfs filesystem mkswapfile --size "${SWAP_GB}G" "$f" >/dev/null
  else
    dd if=/dev/zero of="$f" bs=1M count=$((SWAP_GB * 1024)) status=none
    chmod 600 "$f"
    mkswap "$f" >/dev/null
  fi
  ok "swapfile: ${SWAP_GB} GiB"
}

# ----------------------------------------------------------------------------
# 10. /etc/fstab újragenerálása (UUID-alapú, rendezett, duplikáció nélkül)
# ----------------------------------------------------------------------------
generate_fstab() {
  local uuid_root uuid_boot uuid_efi
  uuid_root=$(blkid -s UUID -o value "$P_ROOT")
  uuid_boot=$(blkid -s UUID -o value "$P_BOOT")
  uuid_efi=$(blkid -s UUID -o value "$P_EFI")

  [[ -n $uuid_root && -n $uuid_boot && -n $uuid_efi ]] \
    || die "nem sikerült lekérni egy vagy több UUID-t."

  {
    echo "# /etc/fstab – generálta: ubuntu-btrfs-install.sh ($(date -I))"
    echo "# <forrás>  <mountpoint>  <típus>  <opciók>  <dump>  <fsck>"
    local entry sv mp
    for entry in "${SUBVOLS[@]}"; do
      sv=${entry%%:*}
      mp=${entry#*:}
      printf 'UUID=%s  %s  btrfs  %s,subvol=%s  0  0\n' \
        "$uuid_root" "$mp" "$BTRFS_OPTS" "$sv"
    done
    printf 'UUID=%s  /boot      ext4  defaults  0  2\n' "$uuid_boot"
    printf 'UUID=%s  /boot/efi  vfat  umask=0077  0  1\n' "$uuid_efi"
    printf '/swap/swapfile  none  swap  defaults  0  0\n'
  } > "$TARGET/etc/fstab"

  chmod 644 "$TARGET/etc/fstab"
  ok "fstab generálva"
}

# ----------------------------------------------------------------------------
# 11. Kernel-API-k bind mountolása a chroot-hoz
# ----------------------------------------------------------------------------
bind_mounts() {
  local d
  for d in dev dev/pts proc sys run; do
    mkdir -p "$TARGET/$d"
    if ! mountpoint -q "$TARGET/$d"; then
      mount --rbind "/$d" "$TARGET/$d"
      mount --make-rslave "$TARGET/$d"
    fi
  done
  cp -L /etc/resolv.conf "$TARGET/etc/resolv.conf"
}

# ----------------------------------------------------------------------------
# 12. A chroot-ban futó konfigurációs szkript: írja a célba, majd futtatja
#     A heredoc tartalma szándékosan 0. oszlopban kezdődik.
# ----------------------------------------------------------------------------
configure_in_chroot() {
  cat > "$TARGET/root/configure.sh" <<'CONFIGURE'
#!/bin/bash
# =============================================================================
# configure.sh – a célrendszer chroot-jában fut.
# Generált fájl: a telepítő szkript része, nem kézzel szerkesztendő.
# =============================================================================
set -Eeuo pipefail
: "${INST_HOST:?hiányzik INST_HOST}"
: "${INST_USER:?hiányzik INST_USER}"
: "${INST_TZ:?hiányzik INST_TZ}"
: "${INST_LOCALE:?hiányzik INST_LOCALE}"
: "${INST_RELEASE:?hiányzik INST_RELEASE}"
export DEBIAN_FRONTEND=noninteractive

step() { echo ">>> $*"; }

step "APT-források (main/restricted/universe/multiverse + security)"
cat > /etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: http://archive.ubuntu.com/ubuntu
Suites: ${INST_RELEASE} ${INST_RELEASE}-updates ${INST_RELEASE}-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu
Suites: ${INST_RELEASE}-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF
rm -f /etc/apt/sources.list

step "Csomaglista és csomagok telepítése"
apt-get update -q
apt-get install -y --no-install-recommends \
  locales linux-generic btrfs-progs \
  grub-efi-amd64 grub-efi-amd64-signed shim-signed efibootmgr \
  snapper grub-btrfs \
  netplan.io sudo ca-certificates curl nano

step "Lokalizáció és időzóna"
{
  echo "${INST_LOCALE} UTF-8"
  echo "en_US.UTF-8 UTF-8"
} > /etc/locale.gen
locale-gen
update-locale LANG="${INST_LOCALE}"
ln -sf "/usr/share/zoneinfo/${INST_TZ}" /etc/localtime
echo "${INST_TZ}" > /etc/timezone

step "Gépnév"
echo "${INST_HOST}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1   localhost
127.0.1.1   ${INST_HOST}
EOF

step "Hálózat (systemd-networkd + netplan, DHCP vezetékes kapcsolaton)"
mkdir -p /etc/netplan
cat > /etc/netplan/01-netcfg.yaml <<EOF
network:
  version: 2
  ethernets:
    all-ethernet:
      match:
        name: "en*"
      dhcp4: true
EOF
chmod 600 /etc/netplan/01-netcfg.yaml
systemctl enable systemd-networkd.service systemd-resolved.service 2>/dev/null || true
ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

step "Felhasználók (root zárolva, sudo-s felhasználó)"
id "${INST_USER}" >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo "${INST_USER}"
passwd -l root >/dev/null

step "Snapper: root-konfiguráció a @snapshots subvolume-hoz"
# A create-config saját .snapshots subvolume-ot hozna létre. Azt eldobjuk,
# és a boot-kor az fstab-ban definiált @snapshots mountol a helyére.
if ! snapper --no-dbus list-configs 2>/dev/null | grep -q '^root'; then
  snapper --no-dbus -c root create-config /
fi
if btrfs subvolume show /.snapshots >/dev/null 2>&1; then
  btrfs subvolume delete /.snapshots >/dev/null
fi
mkdir -p /.snapshots
chmod 750 /.snapshots

# Megtartási szabályok (ésszerű alapértékek)
sed -i \
  -e 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="5"/' \
  -e 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="7"/' \
  -e 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="2"/' \
  -e 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="3"/' \
  -e 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/' \
  /etc/snapper/configs/root

systemctl enable snapper-timeline.timer snapper-cleanup.timer grub-btrfsd.service \
  2>/dev/null || true

step "Bootloader (GRUB, UEFI)"
grub-install --target=x86_64-efi --efi-directory=/boot/efi \
             --bootloader-id=ubuntu --recheck
update-grub
update-initramfs -u -k all

step "Takarítás és reprodukálhatóság"
apt-get clean
rm -rf /var/lib/apt/lists/*
: > /etc/machine-id    # első boot-kor systemd generálja újra

echo ">>> configure: kész"
CONFIGURE
  chmod 755 "$TARGET/root/configure.sh"

  chroot "$TARGET" /usr/bin/env \
    INST_HOST="$INST_HOST" \
    INST_USER="$INST_USER" \
    INST_TZ="$INST_TZ" \
    INST_LOCALE="$INST_LOCALE" \
    INST_RELEASE="$INST_RELEASE" \
    /bin/bash /root/configure.sh 2>&1 | tee -a "$LOGFILE"

  rm -f "$TARGET/root/configure.sh"
}

# ----------------------------------------------------------------------------
# 13. Jelszó beállítása (a chroot chpasswd-jével; nem kerül a környezetbe)
# ----------------------------------------------------------------------------
set_password() {
  local pw="${INST_PASSWORD:-}" pw2=""
  if [[ -z $pw ]]; then
    read -rsp "Jelszó a(z) $INST_USER felhasználónak: " pw; echo
    read -rsp "Jelszó megerősítése: " pw2; echo
    [[ $pw == "$pw2" ]] || die "a két jelszó nem egyezik."
  fi
  [[ -n $pw ]] || die "üres jelszó nem megengedett."

  printf '%s:%s\n' "$INST_USER" "$pw" | chroot "$TARGET" chpasswd
  unset pw pw2
  ok "jelszó beállítva"
}

# ----------------------------------------------------------------------------
# 14. Automatikus ellenőrzés: a telepítés hibátlanságának igazolása
# ----------------------------------------------------------------------------
verify_install() {
  log "Önellenőrzés..."
  FAILS=0

  # 14.1 Subvolume-ok léteznek
  local svlist entry sv
  svlist=$(btrfs subvolume list "$TARGET" | awk '{print $NF}')
  for entry in "${SUBVOLS[@]}"; do
    sv=${entry%%:*}
    if grep -qx "$sv" <<<"$svlist"; then
      ok "subvolume: $sv"
    else
      bad "subvolume hiányzik: $sv"
    fi
  done

  # 14.2 fstab: nincs duplikált mountpoint
  local dups
  dups=$(awk '!/^#/ && NF>=2 {print $2}' "$TARGET/etc/fstab" | sort | uniq -d)
  if [[ -z $dups ]]; then
    ok "fstab: nincs duplikált mountpoint"
  else
    bad "fstab duplikált mountpoint: $dups"
  fi

  # 14.3 fstab: minden UUID létezik a rendszerben
  local -a uuids
  mapfile -t uuids < <(awk '/^UUID=/ {sub("UUID=", "", $1); print $1}' "$TARGET/etc/fstab")
  local u missing=0
  for u in "${uuids[@]}"; do
    blkid -U "$u" >/dev/null 2>&1 || missing=1
  done
  if (( missing == 0 )); then
    ok "fstab: minden UUID létezik"
  else
    bad "fstab: ismeretlen UUID"
  fi

  # 14.4 Kernel és initramfs
  if compgen -G "$TARGET/boot/vmlinuz-*" >/dev/null; then
    ok "kernel megvan"
  else
    bad "nincs kernel a /boot-ban"
  fi
  if compgen -G "$TARGET/boot/initrd.img-*" >/dev/null; then
    ok "initramfs megvan"
  else
    bad "nincs initramfs a /boot-ban"
  fi

  # 14.5 GRUB: EFI-bináris és a menü a @ subvolume-ra mutat
  if [[ -f $TARGET/boot/efi/EFI/ubuntu/grubx64.efi || \
        -f $TARGET/boot/efi/EFI/ubuntu/shimx64.efi ]]; then
    ok "EFI bootloader megvan"
  else
    bad "EFI bootloader hiányzik"
  fi
  if grep -q 'subvol=@' "$TARGET/boot/grub/grub.cfg" 2>/dev/null; then
    ok "grub.cfg a @ subvolume-ra hivatkozik"
  else
    bad "grub.cfg nem tartalmaz subvol=@ hivatkozást"
  fi

  # 14.6 Snapper konfiguráció
  if chroot "$TARGET" snapper --no-dbus list-configs 2>/dev/null | grep -q '^root'; then
    ok "Snapper: root konfiguráció megvan"
  else
    bad "Snapper: nincs root konfiguráció"
  fi

  # 14.7 Swapfile mérete
  local want=$((SWAP_GB * 1024**3)) have
  have=$(stat -c %s "$TARGET/swap/swapfile" 2>/dev/null || echo 0)
  if (( have >= want )); then
    ok "swapfile: $(( have / 1024**3 )) GiB"
  else
    bad "swapfile hiányos vagy hiányzik"
  fi

  # 14.8 Gépnév és machine-id reset
  if grep -qx "$INST_HOST" "$TARGET/etc/hostname"; then
    ok "gépnév: $INST_HOST"
  else
    bad "gépnév nem egyezik"
  fi
  if [[ ! -s $TARGET/etc/machine-id ]]; then
    ok "machine-id üres (első boot generálja)"
  else
    bad "machine-id nincs kiürítve"
  fi

  if (( FAILS > 0 )); then
    die "az önellenőrzés $FAILS hibát talált; a telepítés NEM tekinthető késznek. Napló: $LOGFILE"
  fi
  ok "minden ellenőrzés sikeres"
}

# ----------------------------------------------------------------------------
# Főfolyamat
# ----------------------------------------------------------------------------
main() {
  parse_args "$@"
  mkdir -p /var/log
  touch "$LOGFILE"

  log "Indítás: disk=$DISK host=$INST_HOST user=$INST_USER release=$INST_RELEASE"
  log "         tz=$INST_TZ locale=$INST_LOCALE swap=${SWAP_GB}G resume=$RESUME"

  check_root
  init_paths

  if (( ! RESUME )); then
    rm -rf "$STATE_DIR"
  fi

  preflight

  if (( CHECK_ONLY )); then
    log "--check-only: kész, semmit nem írtam."
    exit 0
  fi

  confirm

  run_stage tools      install_host_tools
  run_stage partition  partition_disk
  run_stage format     format_fs
  run_stage subvols    create_subvols

  # A mountolás nem állapotjelzett: megszakítás után is újra kell futnia.
  mount_target

  run_stage bootstrap  bootstrap_base
  run_stage swapfile   create_swapfile

  generate_fstab
  bind_mounts

  run_stage configure  configure_in_chroot
  run_stage password   set_password

  verify_install

  log "✅ Telepítés kész és ellenőrzött."
  log "🔁 Indítás előtt vedd ki a live-USB-t, majd reboot."
  log "📄 Napló: $LOGFILE"
}

main "$@"
