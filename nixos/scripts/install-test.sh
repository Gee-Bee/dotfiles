#!/usr/bin/env bash
# Throwaway VM rehearsal of the real installer, so a broken install.sh never
# touches a real disk.
# Usage: bash nixos/scripts/install-test.sh iso [host] | ssh-install <host> | disk
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

usage() {
  echo "usage: $0 iso [host] | ssh-install <host> | disk" >&2
  exit 1
}

mode=${1:-}
host=${2:-}
repo=$(cd "$(dirname "$0")/../.." && pwd)
# Outside the git repo; modules/boot.nix clears /tmp on reboot, so every
# rehearsal starts from scratch.
work=/tmp/test-install
iso_url=https://channels.nixos.org/nixos-unstable/latest-nixos-minimal-x86_64-linux.iso

# qemu and OVMF are the pair every VM mode needs; they are deliberately not
# built in ssh mode.
build_vm_pkgs() {
  qemu=$(nix build --no-link --print-out-paths nixpkgs#qemu_kvm)
  ovmf=$(nix build --no-link --print-out-paths nixpkgs#OVMF.fd)
}

start_harmonia() {
  # The guest pulls closure substitutes from this host cache over QEMU user
  # networking (guest sees it at 10.0.2.2:5000), which is the whole point of
  # the rehearsal. No compression: plain streaming keeps the binary caches
  # shared with the host store.
  harmonia=$(nix build --no-link --print-out-paths nixpkgs#harmonia)
  cat > "$work/harmonia.conf" <<'EOF'
bind = "127.0.0.1:5000"
enable_compression = false
priority = 10
EOF
  # trap cleans up the background server; QEMU must not be exec'd or the
  # trap never runs.
  trap 'kill "${harmonia_pid:-}" 2>/dev/null || true' EXIT INT TERM
  CONFIG_FILE="$work/harmonia.conf" "$harmonia/bin/harmonia-cache" \
    > "$work/harmonia.log" 2>&1 &
  harmonia_pid=$!
}

fetch_iso() {
  [[ -f $work/nixos-minimal.iso ]] && return
  # aria2 has several outputs, so pick the one holding the binary.
  local aria2
  aria2=$(nix build --no-link --print-out-paths nixpkgs#aria2.bin)
  # aria2c resumes on the .part name, then we rename to the expected path.
  "$aria2/bin/aria2c" -c --auto-file-renaming=false -x4 -s4 \
    -d "$work" -o "nixos-minimal.iso.part" "$iso_url" &&
    mv "$work/nixos-minimal.iso.part" "$work/nixos-minimal.iso"
}

fresh_efi_vars() {
  # A fresh copy of the OVMF template: NVRam keeps the guest's EFI boot order
  # private to this rehearsal.
  cp "$ovmf/FV/OVMF_VARS.fd" "$work/OVMF_VARS.fd"
  chmod 0644 "$work/OVMF_VARS.fd"
}

qemu_args_common() {
  qemu_args=(
    -enable-kvm
    -machine q35
    -cpu host
    -smp 2
    -m 6G
    -drive "if=pflash,format=raw,readonly=on,file=$ovmf/FV/OVMF_CODE.fd"
    -drive "if=pflash,format=raw,file=$work/OVMF_VARS.fd"
    -device virtio-vga-gl
    -display "gtk,gl=on"
  )
}

mode_iso() {
  # Optional host: build that configuration so the closure is warmed before
  # the guest fetches it from harmonia.
  if [[ -n $host ]]; then
    [[ -d $repo/nixos/hosts/$host ]] || die "no such host: $host"
    nix build --no-link --accept-flake-config \
      "path:$repo/nixos#nixosConfigurations.$host.config.system.build.toplevel" \
      "path:$repo/nixos#nixosConfigurations.$host.config.system.build.destroyFormatMount"
    nix build --no-link --accept-flake-config --inputs-from "path:$repo/nixos" disko
  fi

  mkdir -p "$work"
  build_vm_pkgs
  start_harmonia
  fetch_iso

  # qemu-img comes from the same build as the emulator, so nothing extra is fetched.
  "$qemu/bin/qemu-img" create -f qcow2 "$work/disk.qcow2" 60G
  fresh_efi_vars

  qemu_args_common
  qemu_args+=(
    # SATA (IDE) emulation matches what the installer sees on the real t530.
    -drive "id=system,if=none,format=qcow2,discard=unmap,cache=none,file=$work/disk.qcow2"
    -device "ide-hd,drive=system,bus=ide.0"
    -drive "id=cd,if=none,media=cdrom,readonly=on,file=$work/nixos-minimal.iso"
    -device "ide-cd,drive=cd,bus=ide.1,bootindex=0"
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22"
    -virtfs "local,path=$repo,mount_tag=dotfiles,security_model=none,readonly=on"
  )
  "${qemu}/bin/qemu-system-x86_64" "${qemu_args[@]}"
}

mode_ssh_install() {
  [[ -n $host && -d $repo/nixos/hosts/$host ]] || die "usage: $0 ssh-install <host>, see nixos/hosts"
  mkdir -p "$work"
  # The remote script stays single-quoted; $host is passed as $1 so the guest
  # shell expands it, not this one.
  ssh -t -p 2222 -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=no \
    nixos@127.0.0.1 "sudo bash -c '
      set -euo pipefail
      grep -q 10.0.2.2:5000 /etc/nix/nix.conf || {
        [[ -L /etc/nix/nix.conf ]] && { cp --remove-destination \"\$(readlink -f /etc/nix/nix.conf)\" /etc/nix/nix.conf; chmod 644 /etc/nix/nix.conf; }
        printf \"%s\n\" \
          \"substituters = http://10.0.2.2:5000?priority=10 https://cache.nixos.org/\" \
          \"require-sigs = false\" >> /etc/nix/nix.conf
        systemctl restart nix-daemon
      }
      # The mountpoint does not exist on a fresh ISO.
      mkdir -p /tmp/dotfiles
      mountpoint -q /tmp/dotfiles || mount -t 9p -o trans=virtio,ro dotfiles /tmp/dotfiles
      bash /tmp/dotfiles/nixos/scripts/install.sh \"\$1\" && poweroff
    ' sh $host" 2>&1 | tee "$work/install.log"
}

mode_disk() {
  [[ -f $work/disk.qcow2 && -f $work/OVMF_VARS.fd ]] ||
    die "$work is empty or was wiped by a reboot; run: $0 iso first"
  build_vm_pkgs

  qemu_args_common
  qemu_args+=(
    -drive "id=system,if=none,format=qcow2,discard=unmap,cache=none,file=$work/disk.qcow2"
    -device "ide-hd,drive=system,bus=ide.0"
    -nic "user,model=virtio-net-pci"
  )
  "${qemu}/bin/qemu-system-x86_64" "${qemu_args[@]}"
}

case $mode in
  iso) mode_iso ;;
  ssh-install) mode_ssh_install ;;
  disk) mode_disk ;;
  *) usage ;;
esac
