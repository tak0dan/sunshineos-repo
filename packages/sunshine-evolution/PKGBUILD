# Maintainer: tak0dan
pkgname=sunshine-evolution
pkgver=1.0.0
pkgrel=1
pkgdesc="Sunshine Evolution Engine: target-state migration of Arch-based systems to the current Sunshine OS"
arch=('any')
url="https://github.com/tak0dan/sunshine-evolution"
license=('GPL-3.0-only')
depends=('python' 'pacman' 'systemd')
optdepends=('gnupg: Stage A trust verification' 'snapper: btrfs recovery checkpoints')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { cd "$srcdir/$pkgname" && tests/run.sh; }
package() {
  cd "$srcdir/$pkgname/engine"
  install -d "$pkgdir/usr/lib/sunshine-evolution"
  cp -a --no-preserve=ownership src fixtures docs evolution README.md "$pkgdir/usr/lib/sunshine-evolution/"
  find "$pkgdir/usr/lib/sunshine-evolution" -name __pycache__ -prune -exec rm -rf {} +
  install -Dm755 ../bin/sunshine-evolve "$pkgdir/usr/bin/sunshine-evolve"
  install -Dm644 ../README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
