# Maintainer: tak0dan
pkgname=sunshine-unison
pkgver=1.1.0
pkgrel=1
pkgdesc="One set of settings for many desktops: ranked stacks for Hyprland, Plasma, XFCE and more (GUI, TUI, CLI)"
arch=('any')
url="https://github.com/tak0dan/sunshine-unison"
license=('GPL-3.0-or-later')
depends=('python' 'python-pyqt6' 'qt6-declarative' 'qt6-svg')
optdepends=('kconfig: KDE Plasma settings' 'xfconf: XFCE and Thunar settings' 'glib2: GTK settings through gsettings' 'hyprland: Hyprland settings' 'qt6-wayland: native Wayland window')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')

package() {
  cd "$pkgname"
  install -Dm755 bin/sunshine-unison "$pkgdir/usr/bin/sunshine-unison"
  install -dm755 "$pkgdir/usr/lib/sunshine-unison/unison/qml" "$pkgdir/usr/share/sunshine-unison/adapters"
  install -m644 unison/*.py "$pkgdir/usr/lib/sunshine-unison/unison/"
  install -m644 unison/qml/* "$pkgdir/usr/lib/sunshine-unison/unison/qml/"
  install -m644 data/settings.toml "$pkgdir/usr/share/sunshine-unison/"
  install -m644 data/adapters/*.toml "$pkgdir/usr/share/sunshine-unison/adapters/"
  install -Dm644 assets/sunshine-unison.desktop "$pkgdir/usr/share/applications/sunshine-unison.desktop"
  install -Dm644 assets/sunshine-unison.svg "$pkgdir/usr/share/icons/hicolor/scalable/apps/sunshine-unison.svg"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
