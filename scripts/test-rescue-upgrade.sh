#!/usr/bin/env bash
# Upgrades the PUBLISHED sunshine-base 0.8-11 (the one that ships the rescue image) to a new sunshine-base in a disposable
# container without network, and checks that the image, its tool, service and boot entries survive, and that removal sticks.
# Dependencies are skipped (-dd); disk, ESP and boot loader commands are stand-ins, the packages and the image are real.
# usage: test-rescue-upgrade.sh sunshine-base-0.8-11-any.pkg.tar.zst NEW   (needs ~3 GB of disk)
#   NEW  a sunshine-base package, or a repository directory (publish-transition.sh OUT/upload) to upgrade from with pacman -S
set -euo pipefail
if [ "${1:-}" != --inside ]; then
  old=$(realpath "${1:?old package}"); new=$(realpath "${2:?new package}")
  exec docker run --rm --memory 2g --network none --name "${NAME:-rescue-upgrade-$$}" -v "$old:/old.pkg.tar.zst:ro" \
    -v "$new:$([ -d "$new" ] && echo /repo || echo /new.pkg.tar.zst):ro" -v "$(realpath "$0"):/test.sh:ro" "${IMAGE:-sunshineos-builder}" bash /test.sh --inside
fi
[ -f /.dockerenv ] || exit 1
set +e
pass=0; failed=0
t()  { local w=$1; shift; if "$@" >/tmp/last 2>&1; then pass=$((pass+1)); echo "  PASS $w"; else failed=$((failed+1)); echo "  FAIL $w"; tail -n 5 /tmp/last | sed 's/^/       | /'; fi; }
tn() { local w=$1; shift; t "$w" bash -c '! "$@"' _ "$@"; }
ISO=/usr/share/sunshine/rescue/sunshineos-rescue.iso
TOOL=/usr/bin/sunshine-rescue-boot
UNIT=/usr/lib/systemd/system/sunshine-rescue-boot.service
SNIP=/etc/grub.d/41_sunshine_rescue
ENTRY=/efi/loader/entries/sunshine-rescue.conf
LINK=/etc/systemd/system/multi-user.target.wants/sunshine-rescue-boot.service
up() {
  [ -d /repo ] || { pacman -Udd --noconfirm /new.pkg.tar.zst; return; }
  # signatures are test-release.sh's job
  printf '[options]\nArchitecture = auto\n[sunshine]\nSigLevel = Never\nServer = file:///repo\n' > /etc/pacman.conf
  rm -f /var/cache/pacman/pkg/sunshine-base-*; pacman -Sy && pacman -Sdd --noconfirm sunshine-base
}
boot_service() { local c; c=$(sed -n 's/^ExecStart=//p' $UNIT); [ -n "$c" ] && systemd-analyze condition $(sed -n 's/^\(ConditionPathExists=.*\)/\1/p' $UNIT) && $c; }

echo "== a system installed with the published sunshine-base"
mkdir -p /etc/sunshine /boot/grub /efi/EFI/systemd /efi/loader/entries; touch /etc/sunshine/.image-build
# stand-ins for what a container has no real version of
s() { printf '#!/bin/bash\n%s\n' "$2" > "$1"; chmod 755 "$1"; }
s /usr/local/bin/findmnt 'echo /dev/fake2'
s /usr/local/bin/blkid 'echo 1111-2222'
s /usr/local/bin/grub-mkconfig 'for f in /etc/grub.d/41_sunshine_rescue; do [ -x $f ] && $f; done > "$2"; :'
s /usr/local/bin/mount 'iso=$3; d=$4; bsdtar -xf "$iso" -C "$d" sunshine/boot/x86_64/vmlinuz-linux sunshine/boot/x86_64/initramfs-linux.img'
s /usr/local/bin/umount 'rm -rf "${1:?}"/sunshine'
s /usr/bin/bootctl 'case $1 in --print-esp-path) echo /efi;; esac; exit 0'
export SUNSHINE_RESCUE_GRUB_MKCONFIG=/usr/local/bin/grub-mkconfig
t "installs the published 0.8-11" pacman -Udd --noconfirm /old.pkg.tar.zst
pacman -Q sunshine-base
t "its tool creates the GRUB and systemd-boot entries from the real image" $TOOL install
t "  ... both exist" test -s $SNIP -a -s $ENTRY -a -s /efi/EFI/sunshine-rescue/vmlinuz-linux
systemctl enable sunshine-rescue-boot.service >/dev/null 2>&1
t "  ... service enabled" test -L $LINK
sum=$(sha256sum < $ISO); ino=$(stat -c %i $ISO); echo "       image: $(stat -c %s $ISO) bytes"
free0=$(df -B1M --output=avail /usr | tail -1)

echo "== upgrade"
t "pacman upgrades to the new sunshine-base" up
cp /tmp/last /tmp/upgrade.log; pacman -Q sunshine-base
t "  ... and says how to remove the image" grep -q 'sunshine-rescue-boot remove' /tmp/upgrade.log
intact() {
  t "$1: image is the same file, unchanged" bash -c "[ \$(stat -c %i $ISO) = $ino ] && [ \"\$(sha256sum < $ISO)\" = '$sum' ] && [ ! -e $ISO.keep ]"
}
intact "after the upgrade"
echo "       disk used by the upgrade: $((free0 - $(df -B1M --output=avail /usr | tail -1))) MiB"
tn "  ... no package owns the image" pacman -Qo $ISO
t "tool is in the new package" pacman -Qo $TOOL
t "service is in the new package" pacman -Qo $UNIT
t "  ... still enabled and valid" bash -c "[ -e $LINK ] && [ \"\$(systemctl is-enabled sunshine-rescue-boot.service)\" = enabled ]"
t "GRUB snippet still emits the menu entry" bash -c "$SNIP | grep -q 'loopback loop'"
t "systemd-boot entry points at an existing image" bash -c "f=\$(grep -o 'img_loop=[^ ]*' $ENTRY | cut -d= -f2) && [ -f \$f ] && [ -s /efi/EFI/sunshine-rescue/initramfs-linux.img ]"
rm -rf $SNIP $ENTRY /efi/EFI/sunshine-rescue /boot/grub/grub.cfg
t "the service recreates lost entries at boot" boot_service
t "  ... GRUB, grub.cfg and systemd-boot" bash -c "test -s $SNIP -a -s $ENTRY -a -s /efi/EFI/sunshine-rescue/vmlinuz-linux && grep -q sunshine-rescue /boot/grub/grub.cfg"

echo "== again, and cut-off upgrades"
t "reinstall" up;  intact "after a reinstall"
ln $ISO $ISO.keep;  t "cut off before the removal: reinstall" up;  intact "  ..."
mv $ISO $ISO.keep;  t "cut off after the removal: next boot restores it" boot_service;  intact "  ..."
mv $ISO $ISO.keep;  t "cut off after the removal: update run again" up;  intact "  ..."
mv $ISO $ISO.keep; pacman -Rdd --noconfirm sunshine-base >/dev/null 2>&1; t "cut off with the package half gone: fresh install" up;  intact "  ..."

echo "== the user removes it"
systemctl enable sunshine-rescue-boot.service >/dev/null 2>&1
t "sunshine-rescue-boot remove" $TOOL remove
gone() { t "$1: image, snippet, entry and ESP files are gone" bash -c "! ls -d $ISO $ISO.keep $SNIP $ENTRY /efi/EFI/sunshine-rescue 2>/dev/null | grep ."; }
gone "after remove"
t "  ... GRUB menu has no rescue entry, service disabled" bash -c "! grep -q sunshine-rescue /boot/grub/grub.cfg && [ ! -L $LINK ]"
t "remove twice is harmless" $TOOL remove
t "next update" up
gone "after the next update"
tn "  ... and the update says nothing about an image" grep -q 'rescue image' /tmp/last
tn "the service condition no longer holds" boot_service
pacman -Rdd --noconfirm sunshine-base >/dev/null 2>&1; t "fresh install" up; gone "after a fresh install"

echo; echo "rescue upgrade: $pass passed, $failed failed"
[ $failed = 0 ]
