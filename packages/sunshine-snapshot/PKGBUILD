# Maintainer: tak0dan
pkgname=sunshine-snapshot
pkgver=0.1.1
pkgrel=1
pkgdesc="Restore points for Sunshine OS: one configured backend (Snapper or Timeshift), obeyed by every pacman hook"
arch=('any')
url="https://github.com/tak0dan/sunshine-snapshot"
license=('GPL-3.0-or-later')
depends=('bash' 'util-linux' 'coreutils' 'sed' 'grep')
optdepends=('snapper: restore points on btrfs' 'snap-pac: paired snapshots around updates on btrfs' 'btrfs-assistant: graphical restore tool on btrfs'
            'timeshift: restore points on ext4, xfs, f2fs and jfs' 'grub-btrfs: boot into a btrfs snapshot')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')

check() { "$srcdir/$pkgname/tests/run.sh"; }

package() {
  cd "$srcdir/$pkgname"
  install -Dm755 bin/sunshine-snapshot "$pkgdir/usr/bin/sunshine-snapshot"
  install -Dm755 bin/sunshine-snapshots-setup "$pkgdir/usr/bin/sunshine-snapshots-setup"
  install -Dm644 -t "$pkgdir/usr/share/libalpm/hooks" hooks/*.hook
  install -Dm644 -t "$pkgdir/usr/lib/systemd/system" systemd/*
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
