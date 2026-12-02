# Maintainer: tak0dan
pkgname=sunshine-handoff
pkgver=0.4.0
pkgrel=1
pkgdesc="Hands Sunshine components over to mainstream pacman/AUR packages, and back, so updates never overwrite them"
arch=('any')
url="https://github.com/tak0dan/sunshine-handoff"
license=('GPL-3.0-or-later')
depends=('python' 'pacman' 'git' 'curl')
makedepends=('git')
optdepends=('base-devel: building AUR and git sources')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { "$srcdir/$pkgname/tests/run.sh"; }
package() {
  cd "$srcdir/$pkgname"
  install -Dm755 bin/sunshine-handoff "$pkgdir/usr/bin/sunshine-handoff"
  install -Dm755 bin/sunshine-sources "$pkgdir/usr/bin/sunshine-sources"
  install -Dm644 -t "$pkgdir/usr/lib/sunshine-handoff" lib/sunshine-handoff/*.py
  install -Dm644 data/package-map.toml "$pkgdir/usr/share/sunshine/package-map.toml"
  install -Dm644 -t "$pkgdir/usr/share/libalpm/hooks" hooks/*.hook
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
