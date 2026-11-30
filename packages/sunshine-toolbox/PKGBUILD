# Maintainer: tak0dan
pkgname=sunshine-toolbox
pkgver=1.0.0
pkgrel=1
pkgdesc="Queueable maintenance, repair and setup tools of Sunshine OS (PyQt6)"
arch=('any')
url="https://github.com/tak0dan/sunshine-toolbox-qt"
license=('GPL-3.0-or-later')
depends=('python' 'python-pyqt6' 'polkit' 'pacman-contrib' 'sudo')
optdepends=('sunshine-base: the Sunshine tools many actions use' 'sunshine-preflight' 'sunshine-mirrors' 'sunshine-snapshot' 'sunshine-handoff'
            'sunshine-pacman-guard' 'konsole: tasks that need your answers' 'inxi: hardware report')
makedepends=('git')
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { cd "$srcdir/$pkgname" && tests/run.sh; }
package() {
  cd "$srcdir/$pkgname"
  install -d "$pkgdir/usr/lib/sunshine-toolbox/sunshine_toolbox" "$pkgdir/usr/share/sunshine-toolbox/catalogue"
  install -m644 sunshine_toolbox/*.py "$pkgdir/usr/lib/sunshine-toolbox/sunshine_toolbox/"
  install -m644 catalogue/*.toml "$pkgdir/usr/share/sunshine-toolbox/catalogue/"
  install -Dm755 bin/sunshine-toolbox "$pkgdir/usr/bin/sunshine-toolbox"
  install -Dm755 bin/sunshine-toolbox-sys "$pkgdir/usr/bin/sunshine-toolbox-sys"
  install -Dm755 bin/sunshine-toolbox-edit "$pkgdir/usr/bin/sunshine-toolbox-edit"
  install -Dm755 bin/sunshine-toolbox-helper "$pkgdir/usr/lib/sunshine-toolbox/sunshine-toolbox-helper"
  install -Dm644 data/org.sunshine.toolbox.policy "$pkgdir/usr/share/polkit-1/actions/org.sunshine.toolbox.policy"
  install -Dm644 data/sunshine-toolbox.desktop "$pkgdir/usr/share/applications/sunshine-toolbox.desktop"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
