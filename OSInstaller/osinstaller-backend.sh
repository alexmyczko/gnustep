#!/bin/bash
# osinstaller-backend.sh - privileged back end of OSInstaller.app
#
# Installs a Debian base system plus GNUstep onto a disk of a UEFI amd64
# machine.  It automates the classic "install GNUstep manually to your
# hard disk" recipe:
#
#   cfdisk / mkfs / mount /target   -> GPT: EFI System Partition + root
#   cdebootstrap sid /target ...    -> cdebootstrap, or debootstrap
#   /etc/fstab, network setup       -> UUID based fstab, DHCP on wired NICs
#   rsync /etc/skel /var/www        -> optional (--copy-skel)
#   chroot: locales, gnustep, ...   -> non-interactive apt-get in a chroot
#   linux-image-amd64               -> installed from the archive
#   mount --bind /dev               -> /dev /dev/pts /proc /sys efivarfs /run
#   grub-install /dev/sda           -> grub-efi-amd64 (x86_64-efi) into ESP
#   useradd / passwd / update-grub  -> done (no sudo: root via su)
#                                      (and "udpate-grub" spelled right)
#
# Only UEFI firmware on x86_64 is supported; legacy BIOS/MBR is refused.
#
# The GUI talks to this script through a tiny line protocol on stdout:
#   @@STEP <n> <total> <title>   a new phase begins
#   @@WARN <text>                non fatal problem
#   @@FAIL <text>                fatal error, script exits non-zero
#   @@DONE                       success
# Everything else is plain log output.  Commands are echoed as "+ cmd".
#
# stdin: line 1 = root password, line 2 = user password.
# Further stdin lines are control commands; "ABORT" (or EOF, i.e. the GUI
# went away) aborts the installation and unmounts the target.

PATH=/usr/sbin:/usr/bin:/sbin:/bin

# Become the leader of our own session so that an abort can kill the
# whole process group (debootstrap, apt-get, dpkg, ...) at once.
if [ -z "$OSI_SESSION" ] && command -v setsid >/dev/null; then
  OSI_SESSION=1 exec setsid -w /bin/bash "$0" "$@"
fi
export PATH LC_ALL=C.UTF-8
set -o pipefail
trap "" PIPE   # keep cleaning up even if the GUI went away
umask 022

TARGET=/target
MODE=erase            # erase | manual
DISK=
ROOT_PART=
ESP_PART=
FORMAT_ESP=1
ESP_SIZE=512          # MiB
FS=ext4
SUITE=trixie
MIRROR=http://deb.debian.org/debian
HOST=gnustep
LOCALE=en_US.UTF-8
TZONE=Etc/UTC
USERNAME=
FULLNAME=
PACKAGES="gnustep gnustep-games gnustep-devel menu wmaker xorg bubblefishymon wmnd pcmciautils mc screen man-db"
COPY_SKEL=0
REMOVABLE=1
BOOTLOADER_ID=debian
DRY=0

usage() {
  cat <<EOF
usage: $0 --disk DEV [options]   (passwords are read from stdin)
  --mode erase|manual   erase whole disk (default) or use existing partitions
  --disk DEV            target disk, e.g. /dev/sda or /dev/nvme0n1
  --root-part DEV       manual mode: partition for /
  --esp-part DEV        manual mode: EFI System Partition
  --no-format-esp       manual mode: keep the ESP contents (other OSes)
  --esp-size MIB        erase mode: size of the ESP (default $ESP_SIZE)
  --fs ext4|xfs|btrfs   root filesystem (default $FS)
  --suite NAME          Debian suite (default $SUITE)
  --mirror URL          Debian mirror (default $MIRROR)
  --hostname NAME       --locale xx_YY.UTF-8   --timezone Area/City
  --username NAME       --fullname "Real Name"
  --packages "LIST"     packages installed with --no-install-recommends
  --copy-skel           copy /etc/skel and /var/www of the live system
  --no-removable        do not install the EFI/BOOT/BOOTX64.EFI fallback
  --bootloader-id ID    EFI boot entry / directory name (default $BOOTLOADER_ID)
  --dry-run             print what would be done, change nothing
EOF
}

while [ $# -gt 0 ]; do
  case $1 in
    --mode) MODE=$2; shift ;;
    --disk) DISK=$2; shift ;;
    --root-part) ROOT_PART=$2; shift ;;
    --esp-part) ESP_PART=$2; shift ;;
    --no-format-esp) FORMAT_ESP=0 ;;
    --esp-size) ESP_SIZE=$2; shift ;;
    --fs) FS=$2; shift ;;
    --suite) SUITE=$2; shift ;;
    --mirror) MIRROR=$2; shift ;;
    --hostname) HOST=$2; shift ;;
    --locale) LOCALE=$2; shift ;;
    --timezone) TZONE=$2; shift ;;
    --username) USERNAME=$2; shift ;;
    --fullname) FULLNAME=$2; shift ;;
    --packages) PACKAGES=$2; shift ;;
    --copy-skel) COPY_SKEL=1 ;;
    --no-removable) REMOVABLE=0 ;;
    --bootloader-id) BOOTLOADER_ID=$2; shift ;;
    --dry-run) DRY=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "@@FAIL unknown option: $1"; exit 2 ;;
  esac
  shift
done

# ------------------------------------------------------------------ #
# helpers

TOTAL=11
STEP=0
FAILED=0
WATCHER=

step() { STEP=$((STEP + 1)); echo "@@STEP $STEP $TOTAL $*"; }
warn() { echo "@@WARN $*"; }
die()  { FAILED=1; echo "@@FAIL $*"; exit 1; }

# run CMD...  - echo and execute, die on failure
run() {
  echo "+ $*"
  if [ "$DRY" = 1 ]; then cat >/dev/null; return 0; fi
  "$@" || die "command failed (status $?): $*"
}

# chroot into the target with a clean, non-interactive environment
in_target() {
  echo "+ [chroot $TARGET] $*"
  if [ "$DRY" = 1 ]; then cat >/dev/null; return 0; fi
  chroot "$TARGET" /usr/bin/env -i \
    HOME=/root TERM=dumb LANG=C.UTF-8 \
    PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true \
    "$@" || die "command failed in chroot (status $?): $*"
}

# put FILE [append]  - write stdin to FILE (shown instead in dry-run mode)
put() {
  if [ "$DRY" = 1 ]; then
    echo "+ ${2:-write} $1:"
    sed 's/^/    | /'
    return 0
  fi
  if [ "$2" = append ]; then
    cat >>"$1" || die "cannot write $1"
  else
    cat >"$1" || die "cannot write $1"
  fi
}

# check COND-MESSAGE: fatal normally, only a warning in dry-run mode
need() {
  if [ "$DRY" = 1 ]; then warn "(dry-run) $*"; else die "$*"; fi
}

TMPF=$(mktemp) || exit 1

cleanup() {
  rm -f "$TMPF"
  [ -n "$WATCHER" ] && kill "$WATCHER" 2>/dev/null
  [ "$DRY" = 1 ] && return
  rm -f "$TARGET/usr/sbin/policy-rc.d" 2>/dev/null
  if mountpoint -q "$TARGET" 2>/dev/null; then
    echo "Unmounting $TARGET ..."
    sync
    umount -R "$TARGET" 2>/dev/null || {
      sleep 2
      umount -R "$TARGET" 2>/dev/null || umount -lR "$TARGET"
    }
  fi
}

on_exit() {
  local rc=$?
  trap - EXIT TERM INT HUP
  cleanup
  if [ $rc -ne 0 ] && [ "$FAILED" = 0 ]; then
    echo "@@FAIL installer exited with status $rc"
  fi
  exit $rc
}
trap on_exit EXIT
trap 'FAILED=1; echo "@@FAIL installation aborted"; exit 130' TERM INT HUP

# ------------------------------------------------------------------ #
# passwords + abort watcher

exec 3<&0
IFS= read -r ROOT_PW || ROOT_PW=
IFS= read -r USER_PW || USER_PW=

(
  while IFS= read -r cmd; do
    [ "$cmd" = ABORT ] && break
  done
  echo "Abort requested - stopping all installer processes ..."
  kill -TERM -- -$$ 2>/dev/null || kill -TERM $$
) <&3 &        # explicit: async jobs would otherwise get /dev/null
WATCHER=$!
# nothing else may read the control pipe (apt, dpkg, ...)
exec 3<&- </dev/null

[ "$DRY" = 1 ] && echo "*** DRY RUN: nothing will be changed ***"

# ------------------------------------------------------------------ #
step "Checking the system"

[ "$(uname -m)" = x86_64 ] || die "only amd64 (x86_64) machines are supported"
if [ ! -d /sys/firmware/efi ]; then
  need "this machine was not booted in UEFI mode (/sys/firmware/efi missing); legacy BIOS is not supported"
fi
if [ "$DRY" != 1 ] && [ "$(id -u)" != 0 ]; then
  die "the installer must run as root"
fi

case $FS in ext4|xfs|btrfs) ;; *) die "unsupported filesystem: $FS" ;; esac
case $MODE in erase|manual) ;; *) die "unknown mode: $MODE" ;; esac
[[ $HOST =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]] \
  || die "invalid hostname: $HOST"
[[ $USERNAME =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "invalid user name: $USERNAME"
[[ $SUITE =~ ^[a-z]+$ ]] || die "invalid suite: $SUITE"
[[ $MIRROR =~ ^(https?|ftp|file):// ]] || die "invalid mirror URL: $MIRROR"
[[ $LOCALE =~ ^[A-Za-z_]+(\.[A-Za-z0-9-]+)?(@[a-z]+)?$ ]] || die "invalid locale: $LOCALE"
[[ $ESP_SIZE =~ ^[0-9]+$ ]] && [ "$ESP_SIZE" -ge 100 ] \
  || die "EFI partition must be at least 100 MiB"
[[ $BOOTLOADER_ID =~ ^[A-Za-z0-9_-]+$ ]] || die "invalid bootloader id"
[ -n "$USER_PW" ] || die "no password given for $USERNAME"
[ -n "$ROOT_PW" ] || die "no root password given"
case $ROOT_PW$USER_PW in *$'\n'*) die "passwords may not contain newlines" ;; esac

if command -v cdebootstrap >/dev/null; then
  BOOTSTRAP=cdebootstrap
elif command -v debootstrap >/dev/null; then
  BOOTSTRAP=debootstrap
else
  need "neither cdebootstrap nor debootstrap is installed"
  BOOTSTRAP=debootstrap
fi

tools="lsblk blkid mount umount mountpoint chroot wipefs mkfs.vfat mkfs.$FS udevadm"
[ "$MODE" = erase ] && tools="$tools sgdisk partprobe"
for t in $tools; do
  command -v "$t" >/dev/null || need "required tool '$t' is missing"
done
echo "Bootstrap tool: $BOOTSTRAP"

# is DEV (or anything stacked on it) mounted, swapped on, or held?
in_use() {
  lsblk -nrpo TYPE,MOUNTPOINT "$1" 2>/dev/null |
    awk '$2 != "" || ($1 != "disk" && $1 != "part") { found = 1 }
         END { exit !found }'
}

if [ ! -b "$DISK" ] || [ "$(lsblk -dno TYPE "$DISK" 2>/dev/null)" != disk ]; then
  need "$DISK is not a disk"
fi
if [ "$(lsblk -dno RO "$DISK" 2>/dev/null | tr -d ' ')" = 1 ]; then
  need "$DISK is read-only"
fi
if mountpoint -q "$TARGET" 2>/dev/null; then
  need "$TARGET is already mounted; unmount it first"
fi

if [ "$MODE" = erase ]; then
  in_use "$DISK" && need "$DISK is in use (mounted, swap, LVM or crypt); refusing to erase it"
  size=$(lsblk -bdno SIZE "$DISK" 2>/dev/null)
  [ -n "$size" ] && [ "$size" -lt $(( (ESP_SIZE + 4096) * 1024 * 1024 )) ] \
    && need "$DISK is too small (needs at least $((ESP_SIZE + 4096)) MiB)"
else
  [ -n "$ROOT_PART" ] && [ -n "$ESP_PART" ] || die "manual mode needs --root-part and --esp-part"
  [ "$ROOT_PART" != "$ESP_PART" ] || die "root and EFI partition must differ"
  for p in "$ROOT_PART" "$ESP_PART"; do
    [ -b "$p" ] && [ "$(lsblk -dno TYPE "$p")" = part ] || need "$p is not a partition"
    [ "$(lsblk -dnpo PKNAME "$p" 2>/dev/null)" = "$DISK" ] || need "$p is not on $DISK"
  done
  in_use "$ROOT_PART" && need "$ROOT_PART is in use"
  [ "$(lsblk -dno PTTYPE "$DISK" 2>/dev/null)" = gpt ] \
    || need "$DISK has no GPT partition table (UEFI installs need GPT)"
  ptype=$(lsblk -dno PARTTYPE "$ESP_PART" 2>/dev/null)
  [ "$ptype" = c12a7328-f81f-11d2-ba4b-00a0c93ec93b ] \
    || need "$ESP_PART is not an EFI System Partition (type $ptype)"
  if [ "$FORMAT_ESP" = 1 ]; then
    in_use "$ESP_PART" && need "$ESP_PART is in use"
  else
    [ "$(lsblk -dno FSTYPE "$ESP_PART")" = vfat ] \
      || need "$ESP_PART does not contain a FAT filesystem; it must be formatted"
    lsblk -nro MOUNTPOINT "$ESP_PART" | grep -q . \
      && need "$ESP_PART is mounted; unmount it first"
  fi
fi
echo "Target disk: $DISK ($(lsblk -dno SIZE,MODEL "$DISK" 2>/dev/null | xargs))"

# ------------------------------------------------------------------ #
step "Partitioning $DISK"

if [ "$MODE" = erase ]; then
  # cfdisk replaced by a fixed GPT layout:
  #   1: EFI System Partition (FAT32)   2: Linux x86-64 root
  run wipefs -a "$DISK"
  run sgdisk --zap-all "$DISK"
  run sgdisk -n "1:0:+${ESP_SIZE}M" -t 1:EF00 -c "1:EFI System" \
             -n 2:0:0 -t 2:8304 -c "2:GNUstep" "$DISK"
  run partprobe "$DISK"
  run udevadm settle
  case $DISK in *[0-9]) pfx=${DISK}p ;; *) pfx=$DISK ;; esac
  ESP_PART=${pfx}1
  ROOT_PART=${pfx}2
  FORMAT_ESP=1
  if [ "$DRY" != 1 ]; then
    for i in $(seq 20); do
      [ -b "$ESP_PART" ] && [ -b "$ROOT_PART" ] && break
      sleep 0.5
    done
    [ -b "$ROOT_PART" ] || die "partitions did not appear ($ESP_PART, $ROOT_PART)"
    # stale signatures of previous filesystems
    run wipefs -a "$ESP_PART" "$ROOT_PART"
  fi
else
  echo "Using existing partitions: / = $ROOT_PART, EFI = $ESP_PART"
fi

# ------------------------------------------------------------------ #
step "Creating filesystems and mounting $TARGET"

if [ "$FORMAT_ESP" = 1 ]; then
  run mkfs.vfat -F 32 -n EFI "$ESP_PART"
else
  echo "Keeping existing EFI System Partition $ESP_PART"
fi
case $FS in
  ext4)  run mkfs.ext4 -F -L gnustep "$ROOT_PART" ;;
  xfs)   run mkfs.xfs -f -L gnustep "$ROOT_PART" ;;
  btrfs) run mkfs.btrfs -f -L gnustep "$ROOT_PART" ;;
esac
run mkdir -p "$TARGET"
run mount "$ROOT_PART" "$TARGET"
run mkdir -p "$TARGET/boot/efi"
run mount "$ESP_PART" "$TARGET/boot/efi"

# ------------------------------------------------------------------ #
step "Installing the Debian base system ($SUITE) - this takes a while"

if [ "$BOOTSTRAP" = cdebootstrap ]; then
  run cdebootstrap --arch=amd64 --flavour=standard "$SUITE" "$TARGET" "$MIRROR"
else
  script=
  # older debootstrap versions may not know a new codename yet
  [ -e "/usr/share/debootstrap/scripts/$SUITE" ] \
    || script=/usr/share/debootstrap/scripts/sid
  run debootstrap --arch=amd64 "$SUITE" "$TARGET" "$MIRROR" $script
fi

# ------------------------------------------------------------------ #
step "Configuring fstab, network and hostname"

if [ "$DRY" = 1 ]; then
  ROOT_UUID="<uuid-of-$ROOT_PART>"; ESP_UUID="<uuid-of-$ESP_PART>"
else
  ROOT_UUID=$(blkid -s UUID -o value "$ROOT_PART")
  ESP_UUID=$(blkid -s UUID -o value "$ESP_PART")
  [ -n "$ROOT_UUID" ] && [ -n "$ESP_UUID" ] || die "cannot read filesystem UUIDs"
fi
case $FS in
  ext4) ropts="defaults,errors=remount-ro 0 1" ;;
  *)    ropts="defaults 0 0" ;;
esac
put "$TARGET/etc/fstab" <<EOF
# /etc/fstab: static file system information (written by OSInstaller)
# <file system>                           <mount point> <type> <options> <dump> <pass>
UUID=$ROOT_UUID  /          $FS   $ropts
UUID=$ESP_UUID  /boot/efi  vfat  umask=0077 0 2
proc            /proc      proc   defaults 0 0
EOF

put "$TARGET/etc/hostname" <<< "$HOST"
put "$TARGET/etc/hosts" <<EOF
127.0.0.1	localhost
127.0.1.1	$HOST

::1		localhost ip6-localhost ip6-loopback
ff02::1		ip6-allnodes
ff02::2		ip6-allrouters
EOF

if [ -e /etc/resolv.conf ]; then
  run cp -L /etc/resolv.conf "$TARGET/etc/resolv.conf"
fi

# "auto eth0 / iface eth0 inet dhcp" - for every wired NIC we can see
run mkdir -p "$TARGET/etc/network/interfaces.d"
{
  echo "# /etc/network/interfaces (written by OSInstaller)"
  echo "source /etc/network/interfaces.d/*"
  echo
  echo "auto lo"
  echo "iface lo inet loopback"
  for n in /sys/class/net/*; do
    i=${n##*/}
    [ "$i" = lo ] && continue
    [ -e "$n/device" ] || continue        # virtual interface
    [ "$(cat "$n/type" 2>/dev/null)" = 1 ] || continue   # Ethernet only
    [ -d "$n/wireless" ] && continue      # WLAN needs credentials
    grep -qE '^DEVTYPE=(wlan|wwan|bridge|vlan)' "$n/uevent" 2>/dev/null && continue
    echo
    echo "allow-hotplug $i"
    echo "iface $i inet dhcp"
  done
} > "$TMPF"
put "$TARGET/etc/network/interfaces" < "$TMPF"

if [ "$COPY_SKEL" = 1 ]; then
  for d in /etc/skel /var/www; do
    if [ -d "$d" ]; then
      run mkdir -p "$TARGET$d"
      if command -v rsync >/dev/null; then
        run rsync -a "$d/" "$TARGET$d/"
      else
        run cp -a "$d/." "$TARGET$d/"
      fi
    fi
  done
fi

# ------------------------------------------------------------------ #
step "Preparing the chroot and package sources"

run mount --bind /dev "$TARGET/dev"
run mount --bind /dev/pts "$TARGET/dev/pts"
run mount -t proc proc "$TARGET/proc"
run mount -t sysfs sysfs "$TARGET/sys"
if [ -d /sys/firmware/efi/efivars ]; then
  run mount -t efivarfs efivarfs "$TARGET/sys/firmware/efi/efivars"
fi
run mount -t tmpfs tmpfs "$TARGET/run"

# no daemons may start inside the chroot
put "$TARGET/usr/sbin/policy-rc.d" <<'EOF'
#!/bin/sh
exit 101
EOF
run chmod 755 "$TARGET/usr/sbin/policy-rc.d"

comps="main contrib non-free-firmware"
[ "$SUITE" = buster ] || [ "$SUITE" = bullseye ] && comps="main contrib non-free"
{
  echo "deb $MIRROR $SUITE $comps"
  case $SUITE in
    sid|unstable|experimental) ;;
    *)
      echo "deb $MIRROR $SUITE-updates $comps"
      echo "deb http://security.debian.org/debian-security $SUITE-security $comps"
      ;;
  esac
} > "$TMPF"
put "$TARGET/etc/apt/sources.list" < "$TMPF"

in_target apt-get update

# ------------------------------------------------------------------ #
step "Setting up locale ($LOCALE) and time zone ($TZONE)"

in_target apt-get -y install locales
if [ "$DRY" = 1 ]; then
  line="$LOCALE UTF-8"
else
  line=$(grep -m1 "^$LOCALE " "$TARGET/usr/share/i18n/SUPPORTED")
  [ -n "$line" ] || die "locale $LOCALE is not supported"
fi
put "$TARGET/etc/locale.gen" append <<< "$line"
in_target locale-gen
in_target update-locale "LANG=$LOCALE"
in_target debconf-set-selections \
  <<< "locales locales/default_environment_locale select $LOCALE"

if [ "$DRY" = 1 ] || [ -e "$TARGET/usr/share/zoneinfo/$TZONE" ]; then
  run ln -sf "/usr/share/zoneinfo/$TZONE" "$TARGET/etc/localtime"
  put "$TARGET/etc/timezone" <<< "$TZONE"
else
  warn "unknown time zone $TZONE, keeping UTC"
fi

# ------------------------------------------------------------------ #
step "Installing kernel, GNUstep and the selected software"

# A BIOS boot loader would break this UEFI install, and some old
# package names from the original recipe no longer exist.
wanted="linux-image-amd64 grub-efi-amd64 efibootmgr ifupdown"
for p in $PACKAGES; do
  case $p in
    grub|grub-pc|grub-pc-bin|grub2|grub-legacy|lilo)
      echo "Skipping $p (BIOS boot loader; grub-efi-amd64 is used)"; continue ;;
    x-window-system-core|x-window-system) p=xorg ;;
    man) p=man-db ;;
  esac
  wanted="$wanted $p"
done

if [ "$REMOVABLE" = 1 ]; then extra=true; else extra=false; fi
in_target debconf-set-selections \
  <<< "grub-efi-amd64 grub2/force_efi_extra_removable boolean $extra"

pkgs=()
if [ "$DRY" = 1 ]; then
  pkgs=($wanted isc-dhcp-client)
else
  for p in $wanted; do
    if chroot "$TARGET" apt-cache show "$p" >/dev/null 2>&1; then
      pkgs+=("$p")
    else
      warn "package $p is not available in $SUITE - skipped"
    fi
  done
  for p in isc-dhcp-client dhcpcd-base; do
    if chroot "$TARGET" apt-cache show "$p" >/dev/null 2>&1; then
      pkgs+=("$p"); break
    fi
  done
fi
in_target apt-get -y --no-install-recommends install "${pkgs[@]}"

# start Window Maker with "startx"
if [[ " ${pkgs[*]} " == *" wmaker "* ]]; then
  if [ "$DRY" = 1 ] || [ ! -e "$TARGET/etc/skel/.xinitrc" ]; then
    put "$TARGET/etc/skel/.xinitrc" <<< "exec wmaker"
  fi
fi

# ------------------------------------------------------------------ #
step "Installing the GRUB boot loader (UEFI)"

in_target grub-install --target=x86_64-efi --efi-directory=/boot/efi \
  --bootloader-id="$BOOTLOADER_ID" --recheck
if [ "$REMOVABLE" = 1 ]; then
  # firmware that forgets NVRAM entries still finds EFI/BOOT/BOOTX64.EFI
  in_target grub-install --target=x86_64-efi --efi-directory=/boot/efi \
    --removable --no-nvram
fi
in_target update-grub

# ------------------------------------------------------------------ #
step "Creating user $USERNAME and setting passwords"

groups=
for g in audio video cdrom plugdev netdev users dialout; do
  if [ "$DRY" = 1 ] || chroot "$TARGET" getent group "$g" >/dev/null; then
    groups=${groups:+$groups,}$g
  fi
done
in_target useradd -m -s /bin/bash -c "$FULLNAME" ${groups:+-G "$groups"} "$USERNAME"

echo "+ chpasswd (passwords not shown)"
if [ "$DRY" != 1 ]; then
  printf '%s:%s\nroot:%s\n' "$USERNAME" "$USER_PW" "$ROOT_PW" |
    chroot "$TARGET" chpasswd || die "setting passwords failed"
fi
unset ROOT_PW USER_PW

# ------------------------------------------------------------------ #
step "Finishing"

run rm -f "$TARGET/usr/sbin/policy-rc.d"
in_target apt-get clean
run sync
cleanup
WATCHER=
echo "The new system is installed on $ROOT_PART (EFI: $ESP_PART)."
echo "@@DONE"
exit 0
