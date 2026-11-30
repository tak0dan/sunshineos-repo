# Maintainer: tak0dan
pkgname=sunshine-preflight
pkgver=0.1.0
pkgrel=1
pkgdesc="Checks before a system update (space, lock, keyring, NVIDIA/kernel match, power, network) with a sleep inhibitor"
arch=('any')
url="https://github.com/tak0dan/sunshine-preflight"
license=('GPL-3.0-or-later')
depends=('python' 'pacman' 'curl' 'systemd')
optdepends=('pacman-contrib: checkupdates for the NVIDIA check')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { "$srcdir/$pkgname/tests/run.sh"; }
package() {
  cd "$srcdir/$pkgname"
  install -Dm755 bin/sunshine-preflight "$pkgdir/usr/bin/sunshine-preflight"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
