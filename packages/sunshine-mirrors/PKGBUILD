# Maintainer: tak0dan
pkgname=sunshine-mirrors
pkgver=0.1.0
pkgrel=1
pkgdesc="Safe pacman mirror ranking: validated before use, with backups and restore"
arch=('any')
url="https://github.com/tak0dan/sunshine-mirrors"
license=('GPL-3.0-or-later')
depends=('bash' 'curl' 'coreutils')
optdepends=('rate-mirrors: preferred ranking tool' 'reflector: fallback ranking tool')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { "$srcdir/$pkgname/tests/run.sh"; }
package() {
  cd "$srcdir/$pkgname"
  install -Dm755 bin/sunshine-mirrors "$pkgdir/usr/bin/sunshine-mirrors"
  install -Dm644 -t "$pkgdir/usr/lib/systemd/system" systemd/*
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
