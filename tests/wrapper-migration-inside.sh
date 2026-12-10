#!/usr/bin/env bash
# Real pacman transactions, fixture upstream payloads, and the seven published
# wrapper archives mounted read-only. Must never be run against the host.
set -euo pipefail
[[ -f /.dockerenv && -d /test ]] || { echo 'container only' >&2; exit 1; }
export LC_ALL=C
mkdir -p /tmp/build /tmp/repo /tmp/old
useradd -m migration-builder
chown migration-builder /tmp/build
build() {
  local name=$1 version=$2 dest=$3 dependencies=${4:-}
  local work=/tmp/build/$name
  mkdir -p "$work"
  printf 'pkgname=%q\npkgver=%q\npkgrel=1\narch=(any)\nlicense=(MIT)\n' "$name" "$version" > "$work/PKGBUILD"
  printf 'depends=(%s)\n' "$dependencies" >> "$work/PKGBUILD"
  if [[ $name = migration-browser ]]; then echo "provides=('migration-web-browser=2')" >> "$work/PKGBUILD"; fi
  if [[ $name = sunshine-base && $version = 2 ]]; then
    echo 'package() { cp -a /test/overlay/. "$pkgdir/"; }' >> "$work/PKGBUILD"
    # The complete overlay includes real production commands unrelated to this
    # fixture: package only the migration helper, hook and service under test.
    sed -i 's|cp -a /test/overlay/. "$pkgdir/"|cp -a /tmp/migration-overlay/. "$pkgdir/"|' "$work/PKGBUILD"
  elif [[ $name = sunshine-app-payload ]]; then
    echo 'package() { install -Dm644 /dev/null "$pkgdir/usr/lib/migration-test/own-payload"; }' >> "$work/PKGBUILD"
  else
    echo 'package() { install -Dm644 /dev/null "$pkgdir/usr/share/migration-test/$pkgname"; }' >> "$work/PKGBUILD"
  fi
  chown -R migration-builder "$work"
  (cd "$work" && runuser -u migration-builder -- makepkg --nodeps --noconfirm >/tmp/build.log 2>&1) || { cat /tmp/build.log; exit 1; }
  cp "$work"/*.pkg.tar.zst "$dest/"
}
# Explicitly a test repository; production signature policy is not exercised here.
cat > /etc/pacman.conf <<'CONF'
[options]
Architecture = auto
SigLevel = Never
LocalFileSigLevel = Never
[migration-test]
Server = file:///tmp/repo
CONF
mkdir -p /tmp/migration-overlay
for file in usr/lib/sunshine/migrate-wrappers usr/lib/sunshine/pre-update.d/20-migrate-wrappers \
    usr/lib/systemd/system/sunshine-wrapper-migration.service usr/share/libalpm/hooks/96-sunshine-wrappers.hook; do
  install -D -m "$(stat -c %a "/test/overlay/$file")" "/test/overlay/$file" "/tmp/migration-overlay/$file"
done
# All seven archives are actual published wrappers; don't execute archive code.
mapfile -t wrappers < <(find /published -maxdepth 1 -name 'sunshine-app-desktop-*.pkg.tar.zst' | sort)
[[ ${#wrappers[@]} = 7 ]]
for archive in "${wrappers[@]}"; do
  ! bsdtar -tf "$archive" | grep -Eq '^\.INSTALL$|^usr/(s?bin|lib)/'
done
mapfile -t deps < <(for archive in "${wrappers[@]}"; do bsdtar -xOf "$archive" .PKGINFO; done | sed -n 's/^depend = //p' | sort -u)
for dependency in "${deps[@]}"; do
  [[ $dependency =~ ^[a-z0-9+_.-]+$ ]]
  [[ $dependency = sunshine-base ]] && continue
  pacman -Qq "$dependency" >/dev/null 2>&1 || build "$dependency" 1 /tmp/repo
done
build sunshine-base 1 /tmp/old
build sunshine-base 2 /tmp/repo
build migration-browser 2 /tmp/repo
(cd /tmp/repo && repo-add -q migration-test.db.tar.gz ./*.pkg.tar.zst)
pacman -Sy --noconfirm >/tmp/pacman-sync.log 2>&1
# Reproduce the obsolete wrapper target failing against the upstream-only set.
if pacman -Sp sunshine-app-desktop-gnome >/tmp/obsolete.log 2>&1; then exit 1; fi
grep -q 'target not found: sunshine-app-desktop-gnome' /tmp/obsolete.log
echo 'PASS obsolete Sunshine desktop target is unavailable from upstream-only repository'
pacman -U --noconfirm /tmp/old/sunshine-base-*.pkg.tar.zst >/tmp/old.log 2>&1
pacman -S --noconfirm --asdeps "${deps[@]/sunshine-base}" migration-browser >/tmp/deps.log 2>&1 || {
  # The empty replacement above is not a pacman target.
  nonbase=(); for dependency in "${deps[@]}"; do [[ $dependency = sunshine-base ]] || nonbase+=("$dependency"); done
  pacman -S --noconfirm --asdeps "${nonbase[@]}" migration-browser >/tmp/deps.log 2>&1
}
pacman -U --noconfirm "${wrappers[@]}" >/tmp/wrappers.log 2>&1
# Package files and reason flags must survive wrapper retirement.
pacman -Syu --noconfirm >/tmp/first-update.log 2>&1
[[ $(pacman -Q sunshine-base) = 'sunshine-base 2-1' ]]
[[ -f /var/lib/sunshine/wrapper-migration-pending ]]
pacman -Q sunshine-app-desktop-gnome >/dev/null
[[ ! -e /var/lib/pacman/db.lck ]]
echo 'PASS first real pacman -Syu installs migration and queues without nested pacman'
/usr/lib/sunshine/migrate-wrappers --pending
for archive in "${wrappers[@]}"; do
  name=$(bsdtar -xOf "$archive" .PKGINFO | sed -n 's/^pkgname = //p')
  ! pacman -Qq "$name" >/dev/null 2>&1
done
for dependency in "${deps[@]}"; do
  pacman -Qqe | grep -qx "$dependency"
  [[ $dependency = sunshine-base ]] || [[ -f /usr/share/migration-test/$dependency ]]   # base is the package under test, no marker file
done
[[ ! -e /var/lib/sunshine/wrapper-migration-pending ]]
/usr/lib/sunshine/migrate-wrappers
echo 'PASS seven actual published desktop wrappers removed; installed dependencies retained explicit; idempotent'
# Normal reverse-dependency checks and unknown payload protection.
# Build empty synthetic wrappers with a valid declaration (not a fake executable).
for name in sunshine-app-virtual sunshine-app-blocked; do
  mkdir -p /tmp/build/$name
  dep=migration-web-browser\>=2; [[ $name = sunshine-app-blocked ]] && dep=migration-browser
  printf 'pkgname=%q\npkgver=1\npkgrel=1\narch=(any)\ndepends=(%q)\npackage() { :; }\n' "$name" "$dep" > /tmp/build/$name/PKGBUILD
  chown -R migration-builder /tmp/build/$name
  (cd /tmp/build/$name && runuser -u migration-builder -- makepkg --nodeps --noconfirm >/tmp/build.log 2>&1)
  pacman -U --noconfirm /tmp/build/$name/*.pkg.tar.zst >/tmp/install.log 2>&1
done
build migration-keeper 1 /tmp/old sunshine-app-blocked
pacman -U --noconfirm /tmp/old/migration-keeper-*.pkg.tar.zst >/tmp/install.log 2>&1
pacman -D --asdeps migration-browser >/dev/null
if /usr/lib/sunshine/migrate-wrappers >/tmp/blocked.log 2>&1; then cat /tmp/blocked.log; exit 1; fi
pacman -Q sunshine-app-blocked migration-keeper >/dev/null
pacman -R --noconfirm migration-keeper >/dev/null
/usr/lib/sunshine/migrate-wrappers
pacman -Qqe | grep -qx migration-browser
! pacman -Qq sunshine-app-virtual sunshine-app-blocked >/dev/null 2>&1
build sunshine-app-payload 1 /tmp/old
pacman -U --noconfirm /tmp/old/sunshine-app-payload-*.pkg.tar.zst >/tmp/install.log 2>&1
if /usr/lib/sunshine/migrate-wrappers >/tmp/payload.log 2>&1; then exit 1; fi
pacman -Q sunshine-app-payload >/dev/null
[[ -f /usr/lib/migration-test/own-payload ]]
echo 'PASS virtual provider preserved, reverse dependency refuses removal, payload package untouched'
