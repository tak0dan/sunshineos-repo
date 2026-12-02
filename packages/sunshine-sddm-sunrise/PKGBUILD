# Maintainer: tak0dan
pkgname=sunshine-sddm-sunrise
pkgver=1.0.0
pkgrel=1
pkgdesc="SunshineOS 'Sunrise' SDDM login theme, derived from KDE Plasma's Breeze"
arch=('any')
url="https://github.com/tak0dan/sunshine-sddm-sunrise"
license=('GPL-3.0-or-later' 'LGPL-2.0-or-later' 'GPL-2.0-or-later')
# Shared QML modules only; plasma-desktop supplies the translations of the Breeze strings.
depends=('sddm' 'plasma-workspace' 'plasma-desktop' 'libplasma' 'kirigami' 'qt6-declarative' 'qt6-5compat' 'qt6-virtualkeyboard')
optdepends=('sunshine-base: the SunshineOS wallpaper and logo, and sunshine-sddm-theme to select the theme')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { python -I "$srcdir/$pkgname/tests/test_theme.py"; }
package() {
  cd "$srcdir/$pkgname"
  # Explicit modes: a checkout made under umask 077 must still give a world-readable theme.
  local f dest="$pkgdir/usr/share/sddm/themes/sunshine-sunrise"
  install -d -m755 "$pkgdir"{,/usr,/usr/share,/usr/share/sddm,/usr/share/sddm/themes,/usr/share/licenses,/usr/share/licenses/$pkgname} "$dest" "$dest/faces"
  for f in theme/*.qml theme/metadata.desktop theme/theme.conf theme/faces/.face.icon; do
    install -m644 "$f" "$dest/${f#theme/}"
  done
  install -m644 LICENSE LICENSES/*.txt "$pkgdir/usr/share/licenses/$pkgname/"
}
