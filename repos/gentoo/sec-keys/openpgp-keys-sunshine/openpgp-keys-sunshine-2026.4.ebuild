# Copyright 2026 tak0dan
# Distributed under the terms of the GNU General Public License v3
EAPI=8

DESCRIPTION="OpenPGP key that signs the Sunshine OS repositories (2026-D), for sync-openpgp-key-path"
HOMEPAGE="https://github.com/tak0dan/sunshine-keyring"
S="${WORKDIR}"

LICENSE="public-domain"
SLOT="0"
KEYWORDS="~amd64"

# files/sunshine.asc is written by scripts/release-family.sh from the pinned public keyring; it never holds a private key.
src_install() {
	insinto /usr/share/openpgp-keys
	newins "${FILESDIR}/sunshine.asc" sunshine.asc
}
