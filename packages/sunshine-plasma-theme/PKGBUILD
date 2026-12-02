# Maintainer: tak0dan
pkgname=sunshine-plasma-theme
pkgver=4.1.1
pkgrel=1
pkgdesc="Sunshine Plasma 6 Global Theme, widgets, decoration, menu icon and wallpaper"
arch=('any')
url="https://github.com/tak0dan/sunshine-plasma-theme"
license=('GPL-3.0-or-later' 'LicenseRef-SunshineOS-Images')
depends=('plasma-desktop' 'kdeplasma-addons' 'aurorae' 'breeze' 'hicolor-icon-theme')
makedepends=('git' 'python-pillow')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { "$srcdir/$pkgname/tests/run.sh"; }
package() {
  # Build trees may carry unmappable host ACL entries; package only normal file modes and links.
  cp -R "$srcdir/$pkgname/usr" "$srcdir/$pkgname/etc" "$pkgdir/"
  find "$pkgdir" -type d -exec chmod 0755 {} +
  find "$pkgdir/usr" -type f -exec chmod 0644 {} +
}
