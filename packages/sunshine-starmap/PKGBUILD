# Maintainer: tak0dan
pkgname=sunshine-starmap
pkgver=1.0.0
pkgrel=1
pkgdesc="Sunshine OS flavors: the installer's star map where you choose your Sun (Sol, Sirius, future releases)"
arch=('any')
url="https://github.com/tak0dan/sunshine-starmap"
license=('GPL-3.0-or-later')
depends=('python' 'arch-install-scripts' 'curl')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')

package() {
  cd "$pkgname"
  install -Dm755 bin/sunshine-flavor "$pkgdir/usr/bin/sunshine-flavor"
  install -dm755 "$pkgdir/usr/share/sunshine"
  cp -a flavors "$pkgdir/usr/share/sunshine/flavors"
  chmod -R u=rwX,go=rX "$pkgdir/usr/share/sunshine/flavors"
  chmod 755 "$pkgdir"/usr/share/sunshine/flavors/sirius/root/usr/local/bin/*
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
