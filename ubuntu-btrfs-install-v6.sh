#!/usr/bin/env bash
# =============================================================================
# ubuntu-btrfs-install.sh (javított kiadás - v6)
# -----------------------------------------------------------------------------
# Cél: üres (vagy teljesen felülírandó) lemezről reprodukálható Ubuntu telepítés
# btrfs gyökérrel, snapshot-barát subvolume-elrendezéssel (Snapper + grub-btrfs).
#
# Futtatás élő Ubuntu USB-ről, UEFI módban, root jogosultsággal:
#
#   sudo ./ubuntu-btrfs-install-v6.sh --disk /dev/sda --hostname gep --user anna --check-only
#   sudo ./ubuntu-btrfs-install-v6.sh --disk /dev/sda --hostname gep --user anna --locale hu_HU.UTF-8 --yes --password-fd 3 3<<<'TitkosJelszo123!'
#   sudo ./ubuntu-btrfs-install-v6.sh --disk /dev/sda --hostname gep --user anna --skip-partition
#   sudo ./ubuntu-btrfs-install-v6.sh --disk /dev/sda --hostname gep --user anna --resume
#
# Főbb javítások (v6):
#   * Snapper create-config előtti mount-propagáció leválasztása
#     (--make-rprivate / --make-private) és bind+umount tartalék a
#     "moving a mount residing under a shared mount is unsupported" hiba ellen.
#   * systemd-resolved csomag telepítése a chroot csomaglistában, a
#     systemd-resolved.service engedélyezése és a stub-resolv.conf szimbolikus
#     link biztonságos beállítása.
#   * --skip-partition kapcsoló és automatikus EFI/BOOT/ROOT partíciófelismerés.
#   * /tmp és /var/tmp 1777 (sticky bit), locale-biztos chroot, grub-btrfs
#     forrásból (Ubuntu noble repóban nincs apt csomag), PIPESTATUS[0]-alapú
#     hibakód-ellenőrzés.
#
# Kilépési kódok: 0 = siker, 1 = hiba vagy megszakítás.
# =============================================================================

set -Eeuo pipefail
IFS=$'\n\t'

# ----------------------------------------------------------------------------
# Konstansok és alapértékek
# ----------------------------------------------------------------------------
readonly DEFAULT_MIRROR="http://archive.ubuntu.com/ubuntu"
readonly TARGET="/mnt/root"
readonly STATE_DIR="/var/log/ubinstall-state"
readonly LOGFILE="/var/log/ubinstall-$(date +%Y%m%d-%H%M%S).log"
readonly BTRFS_OPTS="noatime,compress=zstd:1,space_cache=v2,discard=async"

# Subvolume:mountpoint párok (a szülő mountpoint mindig a gyerek előtt).
readonly -a SUBVOLS=(
  "@:/"
  "@home:/home"
  "@snapshots:/.snapshots"
  "@var_log:/var/log"
  "@var_cache:/var/cache"
  "@var_tmp:/var/tmp"
  "@tmp:/tmp"
  "@swap:/swap"
)

MIRROR="$DEFAULT_MIRROR"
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
SKIP_PARTITION=0
PASSWORD_FD=""
FAILS=0
CLEANUP_DONE=0

P_EFI=""
P_BOOT=""
P_ROOT=""

# ----------------------------------------------------------------------------
# Naplózás és hibakezelés
# ----------------------------------------------------------------------------
log()  { printf '[%s] %s\n' "$(date +%T)" "$*" | tee -a "$LOGFILE"; }
ok()   { log "  [OK]    $*"; }
warn() { log "  [FIGY]  $*"; }
bad()  { log "  [HIBA]  $*"; FAILS=$((FAILS + 1)); }
die()  { log "HIBA: $*"; exit 1; }

on_error() {
  local rc=$?
  log "VÁRATLAN HIBA (rc=$rc) a(z) $1. sorban, parancs: $2"
  log "Részletek: $LOGFILE"
}
trap 'on_error $LINENO "$BASH_COMMAND"' ERR

unmount_all() {
  (( CLEANUP_DONE )) && return 0
  CLEANUP_DONE=1

  sync || true
  local d
  for d in run sys proc dev/pts dev; do
    if mountpoint -q "$TARGET/$d" 2>/dev/null; then
      umount -R "$TARGET/$d" 2>/dev/null || umount -l "$TARGET/$d" 2>/dev/null || true
    fi
  done
  if mountpoint -q "$TARGET" 2>/dev/null; then
    umount -R "$TARGET" 2>/dev/null || umount -l "$TARGET" 2>/dev/null || true
  fi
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
  --mirror URL        APT/debootstrap tükör (alap: $DEFAULT_MIRROR)
  --tz ZÓNA           Időzóna (alap: $INST_TZ)
  --locale LOCALE     Alap locale (alap: $INST_LOCALE)
  --swap-gb N         Swapfile mérete GB-ban (alap: $SWAP_GB)
  --password-fd FD    Jelszó beolvasása megnyitott file descriptor-ról (ajánlott --yes mellé)
  --skip-partition    Partícionálás átugrása, ha a 3 partíció már létezik (teszteléshez)
  --yes               Nincs megerősítés (automatizáláshoz)
  --resume            Megszakadt futás folytatása a kész lépések kihagyásával
  --check-only        Csak az előellenőrzések; semmit nem ír
  -h, --help          Ez a súgó
EOF
  exit "${1:-0}"
}

parse_args() {
  while (( $# )); do
    case "$1" in
      --disk)           DISK=${2:?"--disk után eszköz kell"};        shift 2 ;;
      --hostname)       INST_HOST=${2:?"--hostname után név kell"};  shift 2 ;;
      --user)           INST_USER=${2:?"--user után név kell"};      shift 2 ;;
      --release)        INST_RELEASE=${2:?};                         shift 2 ;;
      --mirror)         MIRROR=${2:?};                               shift 2 ;;
      --tz)             INST_TZ=${2:?};                              shift 2 ;;
      --locale)         INST_LOCALE=${2:?};                          shift 2 ;;
      --swap-gb)        SWAP_GB=${2:?};                              shift 2 ;;
      --password-fd)    PASSWORD_FD=${2:?};                          shift 2 ;;
      --skip-partition) SKIP_PARTITION=1;                            shift   ;;
      --yes)            ASSUME_YES=1;                                shift   ;;
      --resume)         RESUME=1;                                    shift   ;;
      --check-only)     CHECK_ONLY=1;                                shift   ;;
      -h|--help)        usage 0 ;;
      *) echo "Ismeretlen kapcsoló: $1" >&2; usage 1 ;;
    esac
  done

  [[ -n $DISK && -n $INST_HOST && -n $INST_USER ]] || usage 1

  [[ $INST_HOST =~ ^[a-z0-9][a-z0-9-]{0,62}$ ]] \
    || die "érvénytelen gépnév: $INST_HOST"
  [[ $INST_USER =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] \
    || die "érvénytelen felhasználónév: $INST_USER"
  [[ $SWAP_GB =~ ^[1-9][0-9]*$ ]] \
    || die "a --swap-gb pozitív egész legyen"
  [[ $MIRROR =~ ^https?:// ]] \
    || die "érvénytelen --mirror URL: $MIRROR"
  if [[ -n $PASSWORD_FD ]]; then
    [[ $PASSWORD_FD =~ ^[0-9]+$ ]] || die "érvénytelen --password-fd: $PASSWORD_FD"
  fi
}

resolve_part_path() {
  local disk=$1 n=$2
  local candidate
  if [[ $disk =~ (nvme[0-9]+n[0-9]+|mmcblk[0-9]+|loop[0-9]+)$ ]]; then
    candidate="${disk}p${n}"
  elif [[ $disk == /dev/mapper/* || $disk == /dev/dm-* ]]; then
    candidate="${disk}-part${n}"
  else
    candidate="${disk}${n}"
  fi
  printf '%s' "$candidate"
}

init_paths() {
  DISK=$(readlink -f "$DISK")
  P_EFI=$(resolve_part_path "$DISK" 1)
  P_BOOT=$(resolve_part_path "$DISK" 2)
  P_ROOT=$(resolve_part_path "$DISK" 3)
}

check_root() {
  [[ $EUID -eq 0 ]] || die "root jogosultság szükséges (sudo)."
}

stage_done() { [[ -f "$STATE_DIR/$1.done" ]]; }
stage_mark() { mkdir -p "$STATE_DIR"; date -Iseconds > "$STATE_DIR/$1.done"; ok "kész: $1"; }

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

mount_once() {
  local src=$1 dst=$2
  shift 2
  mkdir -p "$dst"
  if mountpoint -q "$dst"; then
    return 0
  fi
  mount "$@" "$src" "$dst"
}

partitions_exist() {
  [[ -b $P_EFI && -b $P_BOOT && -b $P_ROOT ]]
}

partitions_match_layout() {
  partitions_exist || return 1
  local l1 l2 l3
  l1=$(lsblk -no PARTLABEL "$P_EFI"  2>/dev/null || true)
  l2=$(lsblk -no PARTLABEL "$P_BOOT" 2>/dev/null || true)
  l3=$(lsblk -no PARTLABEL "$P_ROOT" 2>/dev/null || true)
  [[ $l1 == "EFI" && $l2 == "BOOT" && $l3 == "ROOT" ]]
}

# ----------------------------------------------------------------------------
# 1. Előellenőrzések (semmit nem ír)
# ----------------------------------------------------------------------------
preflight() {
  log "Előellenőrzések..."

  [[ -d /sys/firmware/efi ]] \
    || die "nincs UEFI mód (BIOS). Ez a szkript UEFI-re készült."

  [[ -b $DISK ]] || die "$DISK nem blokkeszköz."
  local dtype
  dtype=$(lsblk -dno TYPE "$DISK" 2>/dev/null || true)
  [[ $dtype == disk || $dtype == loop || $dtype == dm ]] \
    || die "$DISK nem támogatott blokkeszköz-típus ($dtype)."

  local size
  size=$(lsblk -bdno SIZE "$DISK")
  local min_size=$(( (20 + SWAP_GB) * 1024**3 ))
  (( size >= min_size )) \
    || die "a lemez túl kicsi (${size} byte); legalább $((20 + SWAP_GB)) GiB ajánlott."
  ok "célemez: $DISK ($(lsblk -dno SIZE "$DISK"))"

  if (( SKIP_PARTITION )) && ! partitions_exist; then
    die "--skip-partition megadva, de hiányzik valamelyik partíció ($P_EFI, $P_BOOT, $P_ROOT)."
  fi

  if lsblk -nro MOUNTPOINT "$DISK" | grep -q .; then
    die "a $DISK valamely partíciója mountolva van; előbb válaszd le."
  fi

  local m src dev_real disk_real
  disk_real=$(readlink -f "$DISK")
  for m in /cdrom /run/initramfs/live /run/live/medium /isodevice; do
    src=$(findmnt -rno SOURCE "$m" 2>/dev/null | head -n1 || true)
    [[ -n $src ]] || continue
    dev_real=$(readlink -f "$src" 2>/dev/null || true)
    [[ -b $dev_real ]] || continue
    if [[ $dev_real == "$disk_real" ]] || lsblk -nro PKNAME "$dev_real" 2>/dev/null | grep -qx "$(basename "$disk_real")"; then
      die "a $DISK a live-rendszer adathordozója; nem törölhető."
    fi
  done
  ok "a célemez nem a live-rendszer adathordozója"

  if (( SKIP_PARTITION )); then
    ok "particionálás átugrása kérve (--skip-partition)"
  elif partitions_match_layout; then
    ok "meglévő EFI/BOOT/ROOT partíciók észlelve (a partition lépés automatikusan kihagyásra kerül)"
  fi

  local mirror_host
  mirror_host=$(printf '%s' "$MIRROR" | sed -E 's|^https?://([^/:]+).*|\1|')
  getent hosts "$mirror_host" >/dev/null \
    || die "nincs hálózat vagy DNS ($mirror_host nem oldható fel)."
  ok "hálózat rendben ($mirror_host)"

  if (( ASSUME_YES )) && [[ -z $PASSWORD_FD && -z ${INST_PASSWORD:-} ]]; then
    die "--yes módban add meg a --password-fd kapcsolót (ajánlott) vagy az INST_PASSWORD változót."
  fi
  if [[ -n ${INST_PASSWORD:-} ]]; then
    warn "INST_PASSWORD környezeti változó használata biztonsági szempontból nem ajánlott; preferáld a --password-fd kapcsolót."
  fi
}

# ----------------------------------------------------------------------------
# 2. Megerősítés
# ----------------------------------------------------------------------------
confirm() {
  log "FIGYELEM: a $DISK lemez adatai módosulnak/formázásra kerülnek:"
  lsblk -o NAME,SIZE,MODEL,FSTYPE,PARTLABEL,MOUNTPOINT "$DISK" | tee -a "$LOGFILE"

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
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q \
    gdisk parted dosfstools e2fsprogs btrfs-progs debootstrap

  local t
  for t in sgdisk partprobe wipefs mkfs.fat mkfs.ext4 mkfs.btrfs btrfs \
           blkid debootstrap chroot findmnt lsblk udevadm chattr; do
    command -v "$t" >/dev/null || die "hiányzó eszköz: $t"
  done
}

# ----------------------------------------------------------------------------
# 4. Partícionálás (GPT): EFI 512 MiB | /boot 2 GiB | gyökér
# ----------------------------------------------------------------------------
partition_disk() {
  if (( SKIP_PARTITION )); then
    if partitions_exist; then
      ok "partícionálás kihagyva (--skip-partition): $P_EFI | $P_BOOT | $P_ROOT"
      return 0
    fi
    die "--skip-partition megadva, de a partíciók nem léteznek: $P_EFI, $P_BOOT, $P_ROOT"
  fi

  if partitions_match_layout; then
    ok "meglévő EFI/BOOT/ROOT partíciók észlelve, partícionálás kihagyva: $P_EFI | $P_BOOT | $P_ROOT"
    return 0
  fi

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
# 6. Btrfs subvolume-ok létrehozása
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

  chattr +C "$top/@swap"

  umount "$top"
  rmdir "$top"
  ok "subvolume-ok létrehozva: ${#SUBVOLS[@]} db"
}

# ----------------------------------------------------------------------------
# 7. Subvolume-ok mountolása a célra (beleértve @snapshots-ot is)
# ----------------------------------------------------------------------------
mount_target() {
  mount_once "$P_ROOT" "$TARGET" -o "subvol=@,$BTRFS_OPTS"

  local entry sv mp
  for entry in "${SUBVOLS[@]}"; do
    sv=${entry%%:*}
    mp=${entry#*:}
    [[ $sv == "@" ]] && continue
    mount_once "$P_ROOT" "$TARGET$mp" -o "subvol=$sv,$BTRFS_OPTS"
  done

  mount_once "$P_BOOT" "$TARGET/boot"
  mount_once "$P_EFI"  "$TARGET/boot/efi"

  chmod 1777 "$TARGET/tmp" "$TARGET/var/tmp"
  ok "célrendszer mountolva: $TARGET"
}

# ----------------------------------------------------------------------------
# 8. Alaprendszer telepítése (debootstrap)
# ----------------------------------------------------------------------------
bootstrap_base() {
  if [[ -f $TARGET/etc/os-release && -x $TARGET/usr/bin/apt-get ]]; then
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

  mkdir -p "$TARGET/swap"
  chattr +C "$TARGET/swap"

  if btrfs filesystem mkswapfile --help >/dev/null 2>&1; then
    btrfs filesystem mkswapfile --size "${SWAP_GB}G" "$f" >/dev/null
  else
    fallocate -l "${SWAP_GB}G" "$f" 2>/dev/null \
      || dd if=/dev/zero of="$f" bs=1M count=$((SWAP_GB * 1024)) status=none
    chmod 600 "$f"
    mkswap "$f" >/dev/null
  fi
  ok "swapfile: ${SWAP_GB} GiB"
}

# ----------------------------------------------------------------------------
# 10. /etc/fstab generálása
# ----------------------------------------------------------------------------
generate_fstab() {
  local uuid_root uuid_boot uuid_efi
  uuid_root=$(blkid -s UUID -o value "$P_ROOT")
  uuid_boot=$(blkid -s UUID -o value "$P_BOOT")
  uuid_efi=$(blkid -s UUID -o value "$P_EFI")

  [[ -n $uuid_root && -n $uuid_boot && -n $uuid_efi ]] \
    || die "nem sikerült lekérni egy vagy több UUID-t."

  local tmp_fstab="$TARGET/etc/fstab.tmp.$$"
  mkdir -p "$TARGET/etc"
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
  } > "$tmp_fstab"

  chmod 644 "$tmp_fstab"
  mv -f "$tmp_fstab" "$TARGET/etc/fstab"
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
# 12. Chroot konfiguráció (locale-biztos, grub-btrfs forrásból, Snapper, resolved)
# ----------------------------------------------------------------------------
configure_in_chroot() {
  cat > "$TARGET/root/configure.sh" <<'CONFIGURE'
#!/bin/bash
set -Eeuo pipefail
: "${INST_HOST:?hiányzik INST_HOST}"
: "${INST_USER:?hiányzik INST_USER}"
: "${INST_TZ:?hiányzik INST_TZ}"
: "${INST_LOCALE:?hiányzik INST_LOCALE}"
: "${INST_RELEASE:?hiányzik INST_RELEASE}"
: "${INST_MIRROR:?hiányzik INST_MIRROR}"
export DEBIAN_FRONTEND=noninteractive

step() { echo ">>> $*"; }

chmod 1777 /tmp /var/tmp

step "APT-források"
mkdir -p /etc/apt/sources.list.d
cat > /etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: ${INST_MIRROR}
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

step "Csomagok telepítése (grub-btrfs nincs a noble repóban -> forrásból)"
apt-get update -q
apt-get install -y --no-install-recommends \
  locales linux-generic btrfs-progs \
  grub-efi-amd64 grub-efi-amd64-signed shim-signed efibootmgr \
  snapper inotify-tools git make \
  netplan.io systemd-resolved sudo ca-certificates curl nano

step "Lokalizáció és időzóna"
{
  echo "${INST_LOCALE} UTF-8"
  echo "en_US.UTF-8 UTF-8"
} > /etc/locale.gen
locale-gen
update-locale LANG="${INST_LOCALE}" LC_ALL=""
export LANG="${INST_LOCALE}"
unset LC_ALL

ln -sf "/usr/share/zoneinfo/${INST_TZ}" /etc/localtime
echo "${INST_TZ}" > /etc/timezone

step "grub-btrfs telepítése forrásból"
rm -rf /tmp/grub-btrfs
git clone --depth 1 https://github.com/Antynea/grub-btrfs.git /tmp/grub-btrfs
make -C /tmp/grub-btrfs install
rm -rf /tmp/grub-btrfs

step "Gépnév"
echo "${INST_HOST}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1   localhost
127.0.1.1   ${INST_HOST}
EOF

step "Hálózat (systemd-networkd + netplan + systemd-resolved)"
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
systemctl enable systemd-networkd.service systemd-resolved.service
ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

step "Felhasználó"
id "${INST_USER}" >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo "${INST_USER}"
passwd -l root >/dev/null

step "Snapper konfiguráció a meglévő @snapshots mounton"
if ! snapper --no-dbus list-configs 2>/dev/null | grep -q '^root'; then
  TMP_SNAP_MNT=$(mktemp -d)
  SNAP_WAS_MOUNTED=0
  if mountpoint -q /.snapshots; then
    SNAP_WAS_MOUNTED=1
    mount --make-rprivate / 2>/dev/null || true
    mount --make-private /.snapshots 2>/dev/null || true
    if ! mount --move /.snapshots "$TMP_SNAP_MNT" 2>/dev/null; then
      mount --bind /.snapshots "$TMP_SNAP_MNT"
      umount /.snapshots
    fi
  fi

  snapper --no-dbus -c root create-config /

  if [[ -d /.snapshots ]] && ! mountpoint -q /.snapshots; then
    if btrfs subvolume show /.snapshots >/dev/null 2>&1; then
      btrfs subvolume delete /.snapshots >/dev/null
    else
      rmdir /.snapshots 2>/dev/null || rm -rf /.snapshots
    fi
    mkdir -p /.snapshots
  fi

  if (( SNAP_WAS_MOUNTED )); then
    if ! mount --move "$TMP_SNAP_MNT" /.snapshots 2>/dev/null; then
      mount --bind "$TMP_SNAP_MNT" /.snapshots
      umount "$TMP_SNAP_MNT"
    fi
  fi
  rmdir "$TMP_SNAP_MNT" 2>/dev/null || true
fi

chmod 750 /.snapshots

sed -i \
  -e 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="5"/' \
  -e 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="7"/' \
  -e 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="2"/' \
  -e 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="3"/' \
  -e 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/' \
  /etc/snapper/configs/root

systemctl enable snapper-timeline.timer snapper-cleanup.timer
if systemctl list-unit-files 2>/dev/null | grep -q '^grub-btrfsd\.service'; then
  systemctl enable grub-btrfsd.service
fi

step "Bootloader (GRUB, UEFI)"
grub-install --target=x86_64-efi --efi-directory=/boot/efi \
             --bootloader-id=ubuntu --recheck
update-grub
update-initramfs -u -k all

step "Takarítás"
apt-get clean
rm -rf /var/lib/apt/lists/*
: > /etc/machine-id

echo ">>> configure: kész"
CONFIGURE
  chmod 755 "$TARGET/root/configure.sh"

  local rc=0
  chroot "$TARGET" /usr/bin/env \
    LC_ALL="C.UTF-8" \
    LANG="C.UTF-8" \
    INST_HOST="$INST_HOST" \
    INST_USER="$INST_USER" \
    INST_TZ="$INST_TZ" \
    INST_LOCALE="$INST_LOCALE" \
    INST_RELEASE="$INST_RELEASE" \
    INST_MIRROR="$MIRROR" \
    /bin/bash /root/configure.sh 2>&1 | tee -a "$LOGFILE"
  rc=${PIPESTATUS[0]}

  rm -f "$TARGET/root/configure.sh"
  (( rc == 0 )) || die "configure.sh hibával lépett ki (rc=$rc)"
}

# ----------------------------------------------------------------------------
# 13. Jelszó beállítása
# ----------------------------------------------------------------------------
set_password() {
  local pw="" pw2=""
  if [[ -n $PASSWORD_FD ]]; then
    IFS= read -r pw <&"$PASSWORD_FD"
  elif [[ -n ${INST_PASSWORD:-} ]]; then
    pw="$INST_PASSWORD"
  else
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
# 14. Automatikus ellenőrzés
# ----------------------------------------------------------------------------
verify_install() {
  log "Önellenőrzés..."
  FAILS=0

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

  if mountpoint -q "$TARGET/.snapshots"; then
    ok "@snapshots mountolva a célrendszeren"
  else
    bad "@snapshots nincs mountolva"
  fi

  local dups
  dups=$(awk '!/^#/ && NF>=2 {print $2}' "$TARGET/etc/fstab" | sort | uniq -d)
  if [[ -z $dups ]]; then
    ok "fstab: nincs duplikált mountpoint"
  else
    bad "fstab duplikált mountpoint: $dups"
  fi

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

  if chroot "$TARGET" snapper --no-dbus list-configs 2>/dev/null | grep -q '^root'; then
    ok "Snapper: root konfiguráció megvan"
  else
    bad "Snapper: nincs root konfiguráció"
  fi

  local want=$((SWAP_GB * 1024**3)) have
  have=$(stat -c %s "$TARGET/swap/swapfile" 2>/dev/null || echo 0)
  if (( have >= want )); then
    ok "swapfile: $(( have / 1024**3 )) GiB"
  else
    bad "swapfile hiányos vagy hiányzik"
  fi

  if lsattr "$TARGET/swap/swapfile" 2>/dev/null | grep -q 'C'; then
    ok "swapfile: CoW kikapcsolva (nocow)"
  else
    bad "swapfile: hiányzik a nocow (C) attribútum"
  fi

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

  log "Indítás: disk=$DISK host=$INST_HOST user=$INST_USER release=$INST_RELEASE mirror=$MIRROR"
  log "         tz=$INST_TZ locale=$INST_LOCALE swap=${SWAP_GB}G resume=$RESUME skip_partition=$SKIP_PARTITION"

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