# Maintainer: tak0dan
pkgname=sunshine-keyring
pkgver=2026.12.01
pkgrel=1
pkgdesc="Sunshine OS signing keys, pinned fingerprints, update channel addresses and the pre-update key check"
arch=('any')
url="https://github.com/tak0dan/sunshine-keyring"
license=('GPL-3.0-or-later')
depends=('pacman' 'gnupg' 'repo-keys')
makedepends=('git')
install=sunshine-keyring.install
source=("$pkgname::git+$url.git#tag=v$pkgver")
sha256sums=('SKIP')
check() { "$srcdir/$pkgname/tests/run.sh"; }
package() {
  cd "$srcdir/$pkgname"
  install -Dm644 keyrings/sunshine-2026.gpg "$pkgdir/usr/share/pacman/keyrings/sunshine-2026.gpg"
  install -Dm644 keyrings/sunshine-2026-trusted "$pkgdir/usr/share/pacman/keyrings/sunshine-2026-trusted"
  install -Dm644 pins/sunshine.pins "$pkgdir/usr/share/repo-keys/sunshine.pins"
  install -Dm644 channels.conf "$pkgdir/usr/share/sunshine/channels.conf"
  install -Dm755 hooks/10-repo-keys "$pkgdir/usr/lib/sunshine/pre-update.d/10-repo-keys"
  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
