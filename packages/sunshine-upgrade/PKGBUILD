# Maintainer: tak0dan
pkgname=sunshine-upgrade
pkgver=1.1.0
pkgrel=1
pkgdesc="Upgrade an installed Sunshine OS in place from the live system, keeping /home, chosen packages and users"
arch=('any')
url="https://github.com/tak0dan/sunshine-upgrade"
license=('GPL-3.0-or-later')
depends=('python' 'arch-install-scripts' 'btrfs-progs' 'util-linux' 'rsync' 'curl')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')

package() {
  cd "$pkgname"
  install -Dm755 bin/sunshine-upgrade "$pkgdir/usr/bin/sunshine-upgrade"
  install -dm755 "$pkgdir/usr/lib/sunshine-upgrade/sunshine_upgrade"
  install -m644 sunshine_upgrade/*.py "$pkgdir/usr/lib/sunshine-upgrade/sunshine_upgrade/"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
