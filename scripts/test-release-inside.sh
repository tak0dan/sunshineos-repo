#!/usr/bin/env bash
# The container side of scripts/test-release.sh. Rewrites the container's pacman setup: never run it anywhere else.
set -uo pipefail
[ -f /.dockerenv ] && [ -d /w/dist ] || { echo "only inside the container of test-release.sh" >&2; exit 1; }
trap 'chown -R "$HOST_UID:$HOST_GID" /w 2>/dev/null' EXIT
umask 022
git config --global --add safe.directory '*'
pass=0; failed=0
ok()  { pass=$((pass+1)); echo "  PASS $*"; }
no()  { failed=$((failed+1)); echo "  FAIL $*"; [ -f /tmp/last ] && tail -n 25 /tmp/last | sed 's/^/       | /'; }
t()   { local what=$1; shift; if "$@" >/tmp/last 2>&1; then ok "$what"; else no "$what (exit $?)"; fi; }
tn()  { local what=$1; shift; if "$@" >/tmp/last 2>&1; then no "$what: succeeded but must fail"; else ok "$what"; fi; }
has() { grep -qE -- "$1" /tmp/last; }
newkey() { gpg --homedir "$1" --batch --pinentry-mode loopback --passphrase '' --status-fd 1 --quick-gen-key "$2" rsa3072 sign never 2>/dev/null | awk '/KEY_CREATED/{print $4}'; }
PINNED_REAL() { sed -n 's/^\([0-9A-F]\{40\}\)$/\1/p' /w/keyring/pins/sunshine.pins; }

if [ "$1" = keys ]; then
  mkdir -m 700 -p /w/keys/old /w/keys/new /w/keys/evil
  OLD=$(newkey /w/keys/old "TEST old <old@test.invalid>"); NEW=$(newkey /w/keys/new "TEST new <new@test.invalid>"); EVIL=$(newkey /w/keys/evil "TEST evil <evil@test.invalid>")
  printf 'OLD=%s\nNEW=%s\nEVIL=%s\n' "$OLD" "$NEW" "$EVIL" > /w/keys/env
  # a test copy of the trust checkout: the throw-away key takes the place of the real one
  real=$(PINNED_REAL)
  sed -i "s/$real/$NEW/" /w/keyring/pins/sunshine.pins /w/dist/overlay/usr/bin/sunshine-converge
  gpg --homedir /w/keys/new --batch --export "$NEW" > /w/keyring/keyrings/sunshine-2026.gpg
  echo "$NEW:4:" > /w/keyring/keyrings/sunshine-2026-trusted
  git -C /w/keyring -c user.name=test -c user.email=test@test.invalid commit -qam "test key"
  for h in /w/keys/*/; do gpgconf --homedir "$h" --kill all; done
  exit 0
fi
. /w/keys/env

echo "== build the packages with the real makepkg"
useradd -m builder 2>/dev/null; mkdir -p /w/pkgs /tmp/build
build() {   # build DIR [SOURCE_REPO]
  rm -rf "/tmp/build/$(basename "$1")"; cp -r "$1" /tmp/build/; local d=/tmp/build/$(basename "$1")
  [ -z "${2:-}" ] || sed -i "s|^source=.*|source=(\"\$pkgname::git+file://$2#branch=$(git -C "$2" rev-parse --abbrev-ref HEAD)\")|" "$d/PKGBUILD"
  chown -R builder "$d"; ( cd "$d" && sudo -H -u builder bash -c "git config --global --add safe.directory '*'; makepkg -df --noconfirm ${NOCHECK:-}" ) && cp "$d"/*.pkg.tar.zst /w/pkgs/
}
chmod -R a+rX /w/repo-keys /w/keyring /w/dist/packages
NOCHECK=--nocheck
[ -d /w/dist/packages/repo-keys ] && t "repo-keys package builds (its unit tests run separately)" build /w/dist/packages/repo-keys /w/repo-keys   # lives in SunshineOS/pkgs now
NOCHECK=
t "sunshine-keyring package builds" build /w/dist/packages/sunshine-keyring /w/keyring
t "sunshine-base package builds from the staged sources" build /w/dist/packages/sunshine-base
cp /w/deps/*.pkg.tar.zst /w/pkgs/
base=$(ls /w/pkgs/sunshine-base-*.pkg.tar.zst); bsdtar -tf "$base" > /tmp/baselist
tn "sunshine-base ships no keys, pins or channel file" grep -E '^usr/share/(pacman/keyrings/|repo-keys/|sunshine/(channels|trust))' /tmp/baselist
bsdtar -tf /w/pkgs/sunshine-keyring-*.pkg.tar.zst > /tmp/last; t "sunshine-keyring ships the hook and the channel file" bash -c 'grep -qx usr/lib/sunshine/pre-update.d/10-repo-keys /tmp/last && grep -qx usr/share/sunshine/channels.conf /tmp/last'

echo "== release script"
export SUNSHINE_KEYRING_SRC=/w/keyring
cp -r /w/keys /tmp/keys; chmod -R go= /tmp/keys; K=/tmp/keys
tn "refuses a key that is not pinned" /w/dist/scripts/release-channels.sh --key-dir $K/old --src /w/src --packages /w/pkgs --out /tmp/rel-bad
t "  ... saying so" has 'not in .*sunshine.pins'
tn "refuses a key directory without a secret key" /w/dist/scripts/release-channels.sh --key-dir /tmp --src /w/src --packages /w/pkgs --out /tmp/rel-bad2
t "release-channels.sh signs and verifies both channels" /w/dist/scripts/release-channels.sh --key-dir $K/new --src /w/src --packages /w/pkgs --out /w/release
cat /tmp/last | grep -E 'signed|ready|version' | sed 's/^/       /'
for f in repo-2026/sunshine.db repo-2026/sunshine.db.sig repo-2026/sunshine.gpg repo-2026/sunshine-trusted tools-2026/manifest.json tools-2026/manifest.json.sig tools-2026/sunshine-tools.tar.gz.sig; do [ -f /w/release/$f ] || no "missing $f"; done
tn "no secret key material in the release" bash -c 'for f in /w/release/*/sunshine.gpg; do gpg --list-packets "$f" | grep -q "secret .*packet" && exit 0; done; exit 1'
# with a passphrase-protected key, given by file (no terminal)
mkdir -m 700 $K/pp; echo s3cret-test > /tmp/pp; PP=$(gpg --homedir $K/pp --batch --pinentry-mode loopback --passphrase-file /tmp/pp --status-fd 1 --quick-gen-key "TEST pp <pp@test.invalid>" rsa3072 sign never 2>/dev/null | awk '/KEY_CREATED/{print $4}'); gpgconf --homedir $K/pp --kill all
t "signs with a passphrase protected key via SUNSHINE_PASSPHRASE_FILE" env SUNSHINE_PASSPHRASE_FILE=/tmp/pp bash -c ". /w/keyring/release/lib.sh; use_key $K/pp; echo x > /tmp/ppf; sign_file /tmp/ppf; gpg --homedir $K/pp --export > /tmp/pp.gpg; check_sig /tmp/pp.gpg $PP /tmp/ppf /tmp/ppf.sig"

echo "== HTTPS server standing in for github.com"
mkdir -p /tmp/tls /tmp/www/tak0dan/sunshineos-repo/releases/download /tmp/www/tak0dan/sunshine-tools/releases/download
( cd /tmp/tls && openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj '/CN=test CA' -keyout ca.key -out ca.crt -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign &&
  openssl req -newkey rsa:2048 -nodes -subj /CN=github.com -keyout s.key -out s.csr &&
  printf 'subjectAltName=DNS:github.com,DNS:archlinux.org\nbasicConstraints=CA:FALSE\nauthorityKeyIdentifier=keyid\nsubjectKeyIdentifier=hash\n' > ext &&
  openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 2 -extfile ext -out s.crt ) >/dev/null 2>&1
cp /tmp/tls/ca.crt /etc/ca-certificates/trust-source/anchors/test.crt; update-ca-trust
echo ok > /tmp/www/index.html
cat > /tmp/serve.py <<'PY'
import functools, http.server, ssl
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, fmt, *a):
        with open("/tmp/http.log", "a") as f: f.write(self.command + " " + self.path + "\n")
s = http.server.ThreadingHTTPServer(("127.0.0.1", 443), functools.partial(H, directory="/tmp/www"))
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain("/tmp/tls/s.crt", "/tmp/tls/s.key")
s.socket = c.wrap_socket(s.socket, server_side=True); s.serve_forever()
PY
python3 -I /tmp/serve.py & SRV=$!; sleep 2
GH=/tmp/www/tak0dan/sunshineos-repo/releases/download
t "the server answers as github.com" curl -fsS https://github.com/index.html

echo "== stand-ins: packages of the Arch repositories that this container lacks, and the old release"
mkdir -p /tmp/arch /tmp/old /tmp/mk
dummy() {  # dummy DEST NAME VERSION [depend...]
  local d=/tmp/mk/$2; rm -rf $d; mkdir -p $d
  { printf 'pkgname=%s\npkgver=%s\npkgrel=%s\narch=(any)\n' "$2" "${3%-*}" "${3##*-}"; printf 'depends=(%s)\n' "${*:4}"; echo 'package() { :; }'; } > $d/PKGBUILD
  chown -R builder $d; ( cd $d && sudo -H -u builder makepkg -df --noconfirm >/dev/null 2>&1 ) && cp $d/*.pkg.tar.zst "$1/"
}
needed=$(for p in /w/pkgs/*.pkg.tar.zst; do bsdtar -xOf $p .PKGINFO | sed -n 's/^depend = //p'; done | sed 's/[<>=].*//' | sort -u)
ours=$(for p in /w/pkgs/*.pkg.tar.zst; do bsdtar -xOf $p .PKGINFO | sed -nE 's/^(pkgname|provides) = ([^<>=]+).*/\2/p'; done)
for d in $(pacman -T $needed rsync snapper); do grep -qx "$d" <<<"$ours" || dummy /tmp/arch "$d" 999-1; done
echo "       stand-ins: $(ls /tmp/arch | sed 's/-999.*//' | tr '\n' ' ')"
( cd /tmp/arch && repo-add -q fakearch.db.tar.gz ./*.pkg.tar.zst )
# the old sunshine-base 0.8-11 with the tools exactly as published; only the key files hold the test's old key
dummy /tmp/old sunshine-migration-engine 0.1.0-1
dummy /tmp/old uni-pkg-git r12.f8e1425-1
od=/tmp/mk/oldbase; mkdir -p $od/tree/usr/bin $od/tree/usr/share/libalpm/hooks $od/tree/usr/share/pacman/keyrings $od/tree/usr/share/sunshine
for f in sunshine-repo sunshine-toolsync sunshine-update-run sunshine-migrate; do install -m755 /w/old-tree/usr/bin/$f $od/tree/usr/bin/; done
cp /w/old-tree/usr/share/libalpm/hooks/{91-sunshine-repo,94-sunshine-migrate}.hook $od/tree/usr/share/libalpm/hooks/
cp -r /w/old-tree/usr/share/sunshine/migrations $od/tree/usr/share/sunshine/
gpg --homedir $K/old --batch --export "$OLD" > $od/tree/usr/share/pacman/keyrings/sunshine.gpg
cp $od/tree/usr/share/pacman/keyrings/sunshine.gpg $od/tree/usr/share/pacman/keyrings/sunshine-tools.gpg
echo "$OLD:4:" > $od/tree/usr/share/pacman/keyrings/sunshine-trusted
printf "pkgname=sunshine-base\npkgver=0.8\npkgrel=11\narch=(any)\ndepends=(bash sudo rsync git python uni-pkg-git snapper sunshine-migration-engine)\noptions=(!strip)\npackage() { cp -a /tmp/mk/oldbase/tree/. \"\$pkgdir/\"; }\n" > $od/PKGBUILD
chown -R builder $od; chmod -R a+rX /tmp/mk; ( cd $od && sudo -H -u builder makepkg -df --noconfirm >/tmp/last 2>&1 ) && cp $od/*.pkg.tar.zst /tmp/old/ || no "old base stand-in"
mkdir $GH/repo; ( set -e; cp /tmp/old/*.pkg.tar.zst $GH/repo/; cd $GH/repo
  for p in *.pkg.tar.zst; do gpg --homedir $K/old --batch --local-user $OLD --detach-sign $p; done
  repo-add -q sunshine.db.tar.gz ./*.pkg.tar.zst
  for k in db files; do rm sunshine.$k; cp sunshine.$k.tar.gz sunshine.$k; gpg --homedir $K/old --batch --local-user $OLD --output sunshine.$k.sig --detach-sign sunshine.$k; cp sunshine.$k.sig sunshine.$k.tar.gz.sig; done
  gpg --homedir $K/old --batch --export $OLD > sunshine.gpg; echo "$OLD:4:" > sunshine-trusted )

echo "== a system installed with the old key"
cp /etc/pacman.conf /tmp/pacman.conf.orig
conf() {  # conf [SUNSHINE_URL SIGLEVEL]
  { printf '[options]\nArchitecture = auto\nSigLevel = Required DatabaseOptional\nLocalFileSigLevel = Optional\n'
    [ -z "${1:-}" ] || printf '\n[sunshine]\nSigLevel = %s\nServer = %s\n' "$2" "$1"
    printf '\n[fakearch]\nSigLevel = Never\nServer = file:///tmp/arch\n'; } > /etc/pacman.conf
}
OLDURL=https://github.com/tak0dan/sunshineos-repo/releases/download/repo
NEWURL=https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026
rm -rf /etc/pacman.d/gnupg; t "pacman-key --init (real)" pacman-key --init
gpg --homedir $K/old --batch --export "$OLD" > /tmp/old.pub; pacman-key --add /tmp/old.pub >/dev/null 2>&1; pacman-key --lsign-key "$OLD" >/dev/null 2>&1
conf $OLDURL "PackageRequired DatabaseOptional"
mkdir -p /var/lib/sunshine/migrations; for m in /w/old-tree/usr/share/sunshine/migrations/*.sh; do echo ok > /var/lib/sunshine/migrations/$(basename $m .sh); done
echo chaotic=off > /tmp/repos.conf; mkdir -p /etc/sunshine; cp /tmp/repos.conf /etc/sunshine/repos.conf
t "installs the old sunshine-base from the old release" pacman -Sy --noconfirm sunshine-base
# systems installed from an image also carry unpackaged copies that come first in PATH
mkdir -p /usr/local/bin; for f in sunshine-repo sunshine-toolsync sunshine-update-run; do cp /usr/bin/$f /usr/local/bin/$f; done
t "before the transition: the published old sunshine-repo is content" /usr/local/bin/sunshine-repo ensure --quiet

echo "== the transition release (real script, old key)"
tn "refuses a new repository signed by an unpinned key" bash -c "rm -rf /tmp/x && mkdir /tmp/x && cp -r /w/release/repo-2026/. /tmp/x/ && gpg --homedir $K/evil --batch --yes --local-user $EVIL --output /tmp/x/sunshine.db.sig --detach-sign /tmp/x/sunshine.db && TRANSITION_OLD_KEY=$OLD /w/dist/scripts/publish-transition.sh --key-dir $K/old --new-repo /tmp/x --out /tmp/tr-bad"
tn "refuses a package that the new key did not sign" bash -c "rm -rf /tmp/x && mkdir /tmp/x && cp -r /w/release/repo-2026/. /tmp/x/ && f=\$(ls /tmp/x/repo-keys-*.zst) && echo x >> \$f && TRANSITION_OLD_KEY=$OLD /w/dist/scripts/publish-transition.sh --key-dir $K/old --new-repo /tmp/x --out /tmp/tr-bad2"
tn "refuses when the old release's trust list names another key" bash -c "cp $GH/repo/sunshine-trusted /tmp/tr.bak; echo $NEW:4: >> $GH/repo/sunshine-trusted; TRANSITION_OLD_KEY=$OLD /w/dist/scripts/publish-transition.sh --key-dir $K/old --new-repo /w/release/repo-2026 --out /tmp/tr-bad3; rc=\$?; cp /tmp/tr.bak $GH/repo/sunshine-trusted; exit \$rc"
tn "with the real default (old fingerprint 2FEC...) the test key directory is refused" /w/dist/scripts/publish-transition.sh --key-dir $K/old --new-repo /w/release/repo-2026 --out /tmp/tr-bad4
t "publish-transition.sh builds and verifies the transition" env TRANSITION_OLD_KEY=$OLD /w/dist/scripts/publish-transition.sh --key-dir $K/old --new-repo /w/release/repo-2026 --out /w/transition
sed -n '/added to/,/dependencies/p' /tmp/last | sed 's/^/       /'
t "the transition does not replace the old trust files" bash -c '! ls /w/transition/upload/sunshine.gpg /w/transition/upload/sunshine-trusted 2>/dev/null'
cp /w/transition/upload/* $GH/repo/
cp -r /w/release/repo-2026 $GH/repo-2026
cp -r /w/release/tools-2026 /tmp/www/tak0dan/sunshine-tools/releases/download/tools-2026

echo "== the update of the old system, with its own old tools"
t "old sunshine-repo still accepts the old release" /usr/local/bin/sunshine-repo ensure --quiet
t "pacman -Sy" pacman -Sy --noconfirm
t "pacman -Su installs the transition" pacman -Su --noconfirm
cp /tmp/last /w/transition-upgrade.log
tn "  no error in the transaction output" grep -E '^error|failed to|could not|call to execv' /w/transition-upgrade.log
t "new sunshine-base, sunshine-keyring and repo-keys installed" pacman -Q sunshine-base sunshine-keyring repo-keys
t "pacman.conf now points at repo-2026" grep -qx "Server = $NEWURL" /etc/pacman.conf
lsigned() { [ "$(gpg --homedir /etc/pacman.d/gnupg --no-permission-warning --lock-never --batch --with-colons --list-keys "$1" 2>/dev/null | awk -F: '$1=="pub"{print $2; exit}')" = f ]; }
t "the new key is trusted by pacman's keyring (post_install)" lsigned $NEW
t "the unpackaged copies are now links to the packaged tools" bash -c 'for f in sunshine-repo sunshine-toolsync sunshine-update-run; do [ "$(readlink /usr/local/bin/$f)" = /usr/bin/$f ] || exit 1; done'
: > /tmp/http.log
t "the next step of the old updater (sunshine-repo ensure) passes the key check on repo-2026" /usr/local/bin/sunshine-repo ensure --quiet
t "  ... against the new channel" grep -q '/download/repo-2026/sunshine.db.sig' /tmp/http.log
tn "  ... and no longer against the old one" grep -q '/download/repo/' /tmp/http.log
t "pacman -Syu from the new channel" pacman -Syu --noconfirm
rm -f /var/cache/pacman/pkg/sunshine-handoff-*
t "installs a package signed by the new key from repo-2026" pacman -S --noconfirm sunshine-handoff
t "repo-keys status is consistent" repo-keys status --name sunshine --populate-trusted /usr/share/pacman/keyrings/sunshine-2026-trusted
t "pacman-key --populate (update retry, fix-pacman) still works" pacman-key --populate sunshine-2026

echo "== sunshine-toolsync on tools-2026"
t "toolsync applies the signed tools release" /usr/bin/sunshine-toolsync update --force
grep -E 'tools (updated|are up)|refused' /tmp/last | sed 's/^/       /'
TL=/tmp/www/tak0dan/sunshine-tools/releases/download/tools-2026
cp -r $TL /tmp/tools.good
printf ' ' >> $TL/manifest.json
tn "refuses an altered manifest" /usr/bin/sunshine-toolsync update --force
cp /tmp/tools.good/manifest.json $TL/
gpg --homedir $K/old --batch --yes --local-user $OLD --output $TL/manifest.json.sig --detach-sign $TL/manifest.json
tn "refuses a manifest signed by the OLD key" /usr/bin/sunshine-toolsync update --force
gpg --homedir $K/evil --batch --yes --local-user $EVIL --output $TL/manifest.json.sig --detach-sign $TL/manifest.json
tn "refuses a manifest signed by a stranger" /usr/bin/sunshine-toolsync update --force
cp /tmp/tools.good/* $TL/

echo "== pre-update hooks run by both update commands"
mkdir -p /tmp/engine/src; printf 'import sys\nopen("/tmp/engine.ran","a").write(" ".join(sys.argv[1:])+"\\n")\nprint("{}")\n' > /tmp/engine/src/engine.py
rm -f /tmp/engine.ran
t "engine wrapper: hook passes, engine runs" env SUNSHINE_ENGINE_DIR=/tmp/engine bash /w/dist/packages/sunshine-update/sunshine-update --apply
t "  ... engine ran" test -f /tmp/engine.ran
cp -r $GH/repo-2026 /tmp/repo2026.good
gpg --homedir $K/evil --batch --yes --local-user $EVIL --output $GH/repo-2026/sunshine.db.sig --detach-sign $GH/repo-2026/sunshine.db
rm -f /tmp/engine.ran
tn "engine wrapper: bad database signature stops the update" env SUNSHINE_ENGINE_DIR=/tmp/engine bash /w/dist/packages/sunshine-update/sunshine-update --apply
tn "  ... the engine did not run" test -f /tmp/engine.ran
cp /etc/pacman.conf /tmp/conf.before; pl=$(wc -l < /var/log/pacman.log)
urun() { env SUNSHINE_UPDATE_HERE=1 SUN_INHIBITED=1 SUNSHINE_SKIP_PREFLIGHT=1 timeout 300 /usr/local/bin/sunshine-update-run </dev/null; }
tn "sunshine-update-run: bad database signature stops the update" urun
t "  ... because of the pre-update check" has '10-repo-keys failed'
t "  ... before pacman did anything" bash -c "[ \$(wc -l < /var/log/pacman.log) = $pl ] && cmp -s /etc/pacman.conf /tmp/conf.before"
cp /tmp/repo2026.good/sunshine.db.sig $GH/repo-2026/
tn "sunshine-repo ensure alone also refuses a bad signature" bash -c "cp /tmp/repo2026.good/sunshine.db $GH/repo-2026/sunshine.db; echo x >> $GH/repo-2026/sunshine.db; /usr/bin/sunshine-repo ensure --quiet"
cp /tmp/repo2026.good/sunshine.db* $GH/repo-2026/
mv $GH/repo-2026 /tmp/repo2026.gone
t "the hook lets the update go on when the repository is unreachable (404)" /usr/lib/sunshine/pre-update.d/10-repo-keys
mv /tmp/repo2026.gone $GH/repo-2026
kill $SRV; wait $SRV 2>/dev/null
t "the hook lets the update go on with no server at all" /usr/lib/sunshine/pre-update.d/10-repo-keys
t "toolsync offline keeps the installed tools" /usr/bin/sunshine-toolsync update
python3 -I /tmp/serve.py & SRV=$!; sleep 2

echo "== sunshine-converge on a system that has nothing of Sunshine"
pacman -Rdd --noconfirm $(pacman -Qq | grep -E '^(sunshine-|repo-keys|uni-pkg-git)') >/dev/null 2>&1
rm -rf /var/lib/repo-keys /etc/pacman.d/gnupg /usr/local/bin/sunshine-*; pacman-key --init >/dev/null 2>&1
conf; rm -f /var/cache/pacman/pkg/sunshine-* /var/cache/pacman/pkg/repo-keys-* /var/lib/pacman/sync/*
# an attacker's release first: its keyring holds only a foreign key
gpg --homedir $K/evil --batch --export "$EVIL" > $GH/repo-2026/sunshine.gpg
timeout 600 bash /w/dist/overlay/usr/bin/sunshine-converge --no-hyprland >/tmp/last 2>&1
t "converge refuses a release without the pinned key" has 'pinned Sunshine key could not be fetched'
tn "  ... and imports nothing" pacman-key --list-keys $EVIL
tn "  ... and installs nothing" pacman -Q sunshine-base
# the real one, with an extra foreign key beside the pinned one
{ cat /tmp/repo2026.good/sunshine.gpg; gpg --homedir $K/evil --batch --export "$EVIL"; } > $GH/repo-2026/sunshine.gpg
timeout 900 bash /w/dist/overlay/usr/bin/sunshine-converge --no-hyprland >/tmp/last 2>&1
cp /tmp/last /w/converge.log
t "converge installs sunshine-base from the signed repository" pacman -Q sunshine-base sunshine-keyring repo-keys
tn "  ... without importing the foreign key" pacman-key --list-keys $EVIL
t "  ... with signatures required" bash -c "grep -A2 '^\[sunshine\]' /etc/pacman.conf | grep -qx 'SigLevel = PackageRequired DatabaseOptional'"

kill $SRV 2>/dev/null
echo; echo "release rehearsal: $pass passed, $failed failed"
[ $failed = 0 ]
