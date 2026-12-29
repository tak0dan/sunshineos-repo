# Copyright 2026 tak0dan
# Distributed under the terms of the GNU General Public License v3
EAPI=8

DESCRIPTION="Sunshine OS command-line tools for Gentoo (doctor, update, snapshot, repos, health, kernel)"
HOMEPAGE="https://github.com/tak0dan/sunshine-tools-gentoo"
SRC_URI="${HOMEPAGE}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-3+"
SLOT="0"
KEYWORDS="~amd64"
RESTRICT="test"	# the upstream suite stubs Portage; it has not been run inside the sandbox

RDEPEND="
	app-shells/bash
	sys-apps/coreutils
	sys-apps/gawk
	sys-apps/sed
	net-misc/curl
"

src_compile() { :; }

src_install() {
	emake DESTDIR="${D}" PREFIX=/usr install
	dodoc README.md
}
