# Maintainer: tak0dan
pkgname=sunshine-evolution
pkgver=1.1.1
pkgrel=1
pkgdesc="Sunshine Evolution Engine: target-state migration of Arch-based systems to the current Sunshine OS"
arch=('any')
url="https://github.com/tak0dan/sunshine-evolution"
license=('GPL-3.0-only')
depends=('python' 'pacman' 'systemd' 'gnupg' 'diffutils' 'libarchive')
# the same engine was first packaged as sunshine-migration-engine (which sunshine-base in [sunshine] depends on): this is its successor
provides=('sunshine-migration-engine=1.1.1')
conflicts=('sunshine-migration-engine')
replaces=('sunshine-migration-engine')
optdepends=('snapper: btrfs recovery checkpoints' 'sunshine-snapshot: restore point before sunshine-state updates')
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
  install -Dm755 -t "$pkgdir/usr/bin" ../bin/sunshine-state ../bin/sunshine-state-release
  install -Dm644 -t "$pkgdir/usr/lib/sunshine-evolution/state/sunshine_state" ../state/sunshine_state/*.py
  install -Dm644 ../state/README.md "$pkgdir/usr/share/doc/$pkgname/sunshine-state.md"
  install -Dm644 ../state/sunshine-state-notice.service "$pkgdir/usr/lib/systemd/system/sunshine-state-notice.service"
  install -Dm644 ../README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
