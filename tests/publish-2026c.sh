#!/usr/bin/env bash
# Disposable-container integration test. Generates and destroys its own signing key.
set -euo pipefail
[ -f /.dockerenv ] || { echo 'run only in a disposable container' >&2; exit 1; }
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'gpgconf --homedir "$work/key" --kill all 2>/dev/null || true; rm -rf "$work"' EXIT
mkdir -m 700 "$work/key"
gpg --homedir "$work/key" --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'Publisher rehearsal <test@invalid>' ed25519 sign 0 >/dev/null 2>&1
key=$(gpg --homedir "$work/key" --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '$1=="fpr"{print $10;exit}')
real=3C3DAF1291CF343D16E2C11C606C659613D69B87
cp -r "$root" "$work/dist"
cp -r "${KEYRING_SRC:?}" "$work/keyring"
# Production stays pinned to C. Only this disposable fixture accepts the generated key.
sed -i "s/$real/$key/g" "$work/dist/scripts/publish-2026c.sh" "$work/keyring/pins/sunshine.pins" "$work/keyring/keyrings/sunshine-2026-trusted"
gpg --homedir "$work/key" --batch --import "$work/keyring/keyrings/sunshine-2026.gpg" >/dev/null 2>&1
gpg --homedir "$work/key" --batch --export E748DE96A5233ECCEA291583D3967EB8630509CB 79E9CC8785123550DA3A8DD907A5CF31B9E0AC54 "$key" > "$work/keyring/keyrings/sunshine-2026.gpg"
export SUNSHINE_KEYRING_SRC="$work/keyring"
mkdir "$work/pkgs" "$work/pkg" "$work/bin"
pkg() {
  local name=$1
  rm -rf "$work/pkg"; mkdir -p "$work/pkg"
  printf 'pkgname = %s\npkgbase = %s\npkgver = 1-1\npkgdesc = test\nurl = https://invalid\nbuilddate = 1\npackager = test\nsize = 1\narch = any\n' "$name" "$name" > "$work/pkg/.PKGINFO"
  if [ "$name" = sunshine-base ]; then echo 'depend = sunshine-keyring' >> "$work/pkg/.PKGINFO"; fi
  if [ "$name" = sunshine-keyring ]; then
    mkdir -p "$work/pkg/usr/share/"{sunshine,repo-keys,pacman/keyrings}
    cp "$work/keyring/channels.conf" "$work/pkg/usr/share/sunshine/"
    cp "$work/keyring/pins/sunshine.pins" "$work/pkg/usr/share/repo-keys/"
    cp "$work/keyring/keyrings/"sunshine-2026{.gpg,-trusted} "$work/pkg/usr/share/pacman/keyrings/"
    (cd "$work/pkg" && bsdtar -cf - .PKGINFO usr) | zstd -q > "$work/pkgs/$name-1-1-any.pkg.tar.zst"
  else
    (cd "$work/pkg" && bsdtar -cf - .PKGINFO) | zstd -q > "$work/pkgs/$name-1-1-any.pkg.tar.zst"
  fi
}
for name in sunshine-base sunshine-keyring repo-keys; do pkg "$name"; done
run() { "$work/dist/scripts/publish-2026c.sh" --key-dir "$work/key" --packages "$work/pkgs" --out "$work/$1" "${@:2}"; }
fails() {
  local label=$1; shift
  if "$@" >"$work/error" 2>&1; then echo "FAIL: $label unexpectedly succeeded" >&2; exit 1; fi
  echo "PASS: $label"
}
run ready >"$work/run.log" 2>&1 || { cat "$work/run.log"; exit 1; }
assets=$work/ready/repo-2026c
for f in sunshine.db sunshine.files sunshine-keys.json sunshine-keys-1.json CHANNEL-TRANSITION.txt SHA256SUMS; do
  test -s "$assets/$f" && test -s "$assets/$f.sig"
  gpg --homedir "$work/key" --batch --verify "$assets/$f.sig" "$assets/$f" >/dev/null 2>&1
done
(cd "$assets" && sha256sum -c SHA256SUMS >/dev/null)
python3 - "$assets/sunshine-keys.json" "$key" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
assert s['serial'] == 1 and sys.argv[2] in s['valid'] and not s['revoked']
assert len(s['valid']) == 3
PY
if [ -n "${REPOKEYS_SRC:-}" ]; then
  python3 -I - "$REPOKEYS_SRC/bin/repo-keys" "$assets" "$key" <<'PY'
import pathlib, runpy, sys
module = runpy.run_path(sys.argv[1])
assets = pathlib.Path(sys.argv[2])
raw = (assets / 'sunshine-keys.json').read_bytes()
sig = (assets / 'sunshine-keys.json.sig').read_bytes()
statement = module['parse_statement'](raw, 'sunshine')
assert statement['serial'] == 1
with module['TempHome']('gpg') as pool:
    pool.import_data((assets / 'sunshine.gpg').read_bytes())
    assert module['trusted_signers']('gpg', pool, {sys.argv[3]}, raw, sig) == {sys.argv[3]}
    assert not module['trusted_signers']('gpg', pool,
        {'E748DE96A5233ECCEA291583D3967EB8630509CB', '79E9CC8785123550DA3A8DD907A5CF31B9E0AC54'}, raw, sig)
print('PASS: real repo-keys accepts C statement only for clients already trusting C')
PY
fi
echo 'PASS: actual package/database/statement signatures and checksums verify'
fails 'refuses a reused output directory' run ready
cp "$work/pkgs/repo-keys-1-1-any.pkg.tar.zst" "$work/pkgs/duplicate-1-1-any.pkg.tar.zst"
fails 'duplicate package name' run duplicate
grep -q 'duplicate package' "$work/error"
rm "$work/pkgs/duplicate-1-1-any.pkg.tar.zst"
sed -i 's/download\/repo-2026c/download\/repo-2026/' "$work/keyring/channels.conf"
fails 'refuses changing the old channel' run old-channel
grep -q 'repo-2026c' "$work/error"
sed -i 's/download\/repo-2026$/download\/repo-2026c/' "$work/keyring/channels.conf"
echo '# stale' >> "$work/keyring/channels.conf"
fails 'stale packaged channel/pins/keyring' run stale
grep -q 'rebuild sunshine-keyring' "$work/error"
sed -i '$d' "$work/keyring/channels.conf"
echo "$real" >> "$work/keyring/pins/sunshine.pins"
fails 'unexpected fourth trust root' run extra-pin
grep -q 'exactly the two old keys and C' "$work/error"
sed -i '$d' "$work/keyring/pins/sunshine.pins"
mkdir "$work/no-key"
fails 'secret key missing' "$work/dist/scripts/publish-2026c.sh" --key-dir "$work/no-key" --packages "$work/pkgs" --out "$work/missing"
grep -q 'secret key' "$work/error"

# Only the external GitHub transport is replaced. All signing and archive operations are real.
cat > "$work/bin/gh" <<'SH'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$*" >> "$GH_LOG"
case "$*" in *repo-2026c*) ;; *) echo 'refusing non-C write' >&2; exit 99;; esac
case "$1 $2" in
  'release view') [ "${GH_EXISTS:-0}" = 1 ];;
  'release create') touch "$GH_STATE/draft";;
  'release upload') [ "${GH_FAIL_UPLOAD:-0}" = 0 ];;
  'release edit') test -e "$GH_STATE/draft"; touch "$GH_STATE/visible";;
  *) exit 98;;
esac
SH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" GH_LOG="$work/gh.log" GH_STATE="$work"
run published --publish >"$work/pub.log" 2>&1 || { cat "$work/pub.log"; exit 1; }
test -e "$work/visible"
tail -n1 "$GH_LOG" | grep -q '^release edit repo-2026c .*--draft=false'
grep -q '^release create repo-2026c .*--draft' "$GH_LOG"
echo 'PASS: all uploads go to new C draft; publication is the last operation'
rm "$work/visible"; : > "$GH_LOG"
fails 'existing channel cannot be overwritten' env GH_EXISTS=1 "$work/dist/scripts/publish-2026c.sh" --key-dir "$work/key" --packages "$work/pkgs" --out "$work/existing" --publish
if grep -q '^release \(create\|upload\|edit\)' "$GH_LOG"; then echo 'FAIL: wrote existing channel' >&2; exit 1; fi
fails 'interrupted upload never publishes draft' env GH_FAIL_UPLOAD=1 "$work/dist/scripts/publish-2026c.sh" --key-dir "$work/key" --packages "$work/pkgs" --out "$work/interrupted" --publish
test ! -e "$work/visible"
echo 'PASS: interrupted upload leaves only an unpublished draft'
echo 'publisher rehearsal: all checks passed (throwaway key removed on exit)'
