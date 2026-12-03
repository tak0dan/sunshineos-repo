# Maintainer: Sunshine OS
pkgname=sunshine-hwdetect
pkgver=0.1.0
pkgrel=1
pkgdesc="Sunshine OS hardware detection: drivers, libraries and firmware for this computer"
arch=(any)
url="https://github.com/tak0dan/sunshine-hwdetect"
license=(GPL-3.0-or-later)
depends=(python pacman pciutils usbutils util-linux kmod hwdata)
optdepends=('snapper: restore point before installing')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')

package() {
  cd "$srcdir/$pkgname"
  umask 022
  install -Dm755 sunshine-hwdetect "$pkgdir/usr/bin/sunshine-hwdetect"
  install -Dm644 data/profiles.toml "$pkgdir/usr/share/sunshine-hwdetect/profiles.toml"
  install -Dm644 -t "$pkgdir/usr/share/sunshine-hwdetect/ids" data/ids/*.ids
  install -Dm644 NOTICE "$pkgdir/usr/share/licenses/$pkgname/NOTICE"
}
