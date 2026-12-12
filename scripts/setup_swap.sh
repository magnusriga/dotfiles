#!/usr/bin/env bash

# ==========================================================
# Disk swap: a swap file as overflow behind zram.
# - Heavy work (large type checks, several agents at once) then slows the
#   machine down instead of the kernel killing processes for lack of memory.
# - zram, where the OS installer set it up, stays the first tier: its
#   priority (zram-generator default 100) is above the swap file's.
# - A machine that already has disk swap (a swap partition, Ubuntu's
#   `/swap.img`, a swap file) is left alone.
# - Size: see `swap_size_gib`.
# ==========================================================
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Below zram, which uses 100.
SWAP_PRIORITY=10

# Swap file size in GiB, printed. 0 means too little free disk space.
# - Memory size, so the machine can hold about twice its memory.
# - At least 16 GiB: a small machine needs the overflow most, and a single
#   large type check alone needs more than 8 GiB.
# - At most 64 GiB: more disk swap than that is too slow to be useful.
# - At most a quarter of the free space on the filesystem, so a small disk
#   keeps room for its data. Under 2 GiB is not worth having.
# - `$1`: Memory in MiB.
# - `$2`: Free space on the filesystem in MiB.
function swap_size_gib() {
  local memory_gib=$((($1 + 1023) / 1024)) disk_gib=$(($2 / 4 / 1024)) size
  size=$memory_gib
  [ "$size" -ge 16 ] || size=16
  [ "$size" -le 64 ] || size=64
  [ "$size" -le "$disk_gib" ] || size=$disk_gib
  [ "$size" -ge 2 ] || size=0
  echo "$size"
}

# ==========================================================
# Machines that get no swap file.
# ==========================================================
# Containers share the host's swap. A chroot is set up from the host.
# Without systemd (minimal containers) the overlay root filesystem below skips the step.
if command -v systemd-detect-virt >/dev/null &&
  { systemd-detect-virt --quiet --container || sudo systemd-detect-virt --quiet --chroot; }; then
  echo "Container or chroot: disk swap is the host's business, skipped."
  exit 0
fi

# Disk swap that is active, or set up in `/etc/fstab` or as a systemd unit.
active_disk_swap=$(swapon --show=NAME --noheadings --raw | { grep -v '^/dev/zram' || true; })
fstab_swap=$(awk '!/^[[:space:]]*#/ && $3 == "swap"' /etc/fstab)
swap_units=$(find /etc/systemd/system -maxdepth 1 -name '*.swap' -not -name '*zram*')
if [ -n "$active_disk_swap$fstab_swap$swap_units" ]; then
  echo "Disk swap already set up, left as it is:"
  printf '%s\n' "$active_disk_swap" "$fstab_swap" "$swap_units" | awk 'NF && !seen[$0]++ { print "  " $0 }'
  exit 0
fi

# Filesystems the kernel supports swap files on. On Btrfs the file goes into
# its own subvolume: a subvolume with an active swap file cannot be
# snapshotted, so it must not be the one snapshots are taken of.
root_fstype=$(findmnt --noheadings --output FSTYPE /)
case "$root_fstype" in
ext4 | xfs)
  SWAP_FILE="/swapfile"
  ;;
btrfs)
  SWAP_FILE="/swap/swapfile"
  # Swap files need all their blocks on one device.
  btrfs_devices=$(sudo btrfs filesystem show / | awk '$1 == "devid"' | wc -l)
  if [ "$btrfs_devices" -ne 1 ]; then
    echo "Btrfs on $btrfs_devices devices: no swap file, Btrfs swap files need a single device."
    exit 0
  fi
  if [ ! -e /swap ]; then
    sudo btrfs subvolume create /swap
  elif ! sudo btrfs subvolume show /swap &>/dev/null; then
    echo "/swap exists and is not a Btrfs subvolume: no swap file. Move it away and re-run to get one."
    exit 0
  fi
  ;;
*)
  echo "Root filesystem is $root_fstype: no swap file (supported on ext4, XFS and Btrfs)."
  exit 0
  ;;
esac

# ==========================================================
# Swap file: created, activated, then added to `/etc/fstab`.
# Activated first, so `/etc/fstab` only ever names a working swap file.
# ==========================================================
if [ -e "$SWAP_FILE" ]; then
  # Left by a run that stopped before `/etc/fstab` was written.
  [ "$(sudo blkid --match-tag TYPE --output value "$SWAP_FILE" || true)" = "swap" ] ||
    die "$SWAP_FILE exists and is not a swap file. Move it away, then re-run."
  echo "Using $SWAP_FILE from an earlier run."
else
  memory_mib=$(awk '$1 == "MemTotal:" { print int($2 / 1024) }' /proc/meminfo)
  free_mib=$(df --block-size=1M --output=avail "$(dirname "$SWAP_FILE")" | tail -n 1 | tr -d ' ')
  size_gib=$(swap_size_gib "$memory_mib" "$free_mib")
  if [ "$size_gib" -eq 0 ]; then
    warn "Only $((free_mib / 1024)) GiB free on /: no swap file. Free some space and re-run to get one."
    exit 0
  fi
  # Written under a temporary name and renamed when complete, so an
  # interrupted run never leaves a half-made file under the real name.
  # `mkswap --file` allocates every block and, on Btrfs, sets NOCOW.
  sudo rm -f "$SWAP_FILE.new"
  sudo mkswap --uuid clear --size "${size_gib}GiB" --file "$SWAP_FILE.new" >/dev/null
  sudo mv "$SWAP_FILE.new" "$SWAP_FILE"
  echo "Created $SWAP_FILE with $size_gib GiB."
fi

swap_active=$(swapon --show=NAME --noheadings --raw)
if ! grep -qxF "$SWAP_FILE" <<<"$swap_active"; then
  sudo swapon --priority "$SWAP_PRIORITY" "$SWAP_FILE"
fi
echo "$SWAP_FILE none swap defaults,pri=$SWAP_PRIORITY 0 0" | sudo tee -a /etc/fstab >/dev/null
# systemd turns `/etc/fstab` into units: reload so it sees the new entry now.
if systemd_running; then
  sudo systemctl daemon-reload
fi
echo "Disk swap active: $SWAP_FILE, priority $SWAP_PRIORITY."
