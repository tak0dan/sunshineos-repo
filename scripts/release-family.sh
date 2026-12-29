#!/usr/bin/env bash
# Builds and signs a release of one member of the Sunshine repository family. Publishes nothing.
#   scripts/release-family.sh --repo gentoo|nix|testing|ferum|sangvine --key-dir DIR --out DIR [--packages DIR] [--stable-packages DIR]
#     gentoo   portage overlay "sunshine-gentoo" (repos/gentoo)          -> OUT/repo-gentoo-<suffix>/
#     nix      nix overlay and flake "sunshine-nix" (repos/nix)          -> OUT/repo-nix-<suffix>/
#     testing  the ALPHA channel: pacman [sunshine-testing] (+ overlay and flake in one tree, repos/testing) -> OUT/repo-testing-<suffix>/
#     ferum    pacman [sunshine-ferum]: the Rust tools of Ferruginea (<tool>-rust, sunshine-ferum-*, sunshine-rust-switch)       -> OUT/repo-ferum-<suffix>/
#     sangvine pacman [sunshine-sangvine]: the Blood tools of Sangvinius (<tool>-blood, sunshine-sangvine-*) -> OUT/repo-sangvine-<suffix>/
#   <suffix> is the one of the pacman release in channels.conf (repo-2026d -> 2026d). Signed with the pinned key, like the pacman repository.
#   --packages         testing, ferum, sangvine: built packages (none: an empty, valid repository). testing: each must be marked "[alpha]" in its
#                      description; ferum: named <tool>-rust, sunshine-ferum-* or sunshine-rust-* (the switch); sangvine: named <tool>-blood, sunshine-sangvine-* or sunshine-blood-* (the compiler)
#   --stable-packages  the stable packages of [sunshine]; a package of these repositories may not share a name or a file with them
# scripts/release-channels.sh --repo X ... calls this script.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
repo=; keydir=; out=; packages=; stable=
while [ $# -gt 0 ]; do case $1 in
  --repo) repo=${2:?}; shift;; --key-dir) keydir=${2:?}; shift;; --out) out=${2:?}; shift;;
  --packages) packages=${2:?}; shift;; --stable-packages) stable=${2:?}; shift;;
  -h|--help) sed -n 2,15p "$0"; exit 0;;
  *) die "unknown option $1";; esac; shift; done
case $repo in gentoo|nix|testing|ferum|sangvine) ;; *) die "--repo gentoo|nix|testing|ferum|sangvine is required";; esac
pacrepo=0; case $repo in testing|ferum|sangvine) pacrepo=1;; esac
[ -n "$keydir" ] && [ -n "$out" ] || die "--key-dir and --out are required (see --help)"
[ -z "$packages$stable" ] || [ $pacrepo = 1 ] || die "--packages and --stable-packages are for --repo testing, ferum and sangvine"
use_key "$keydir"
require_pinned
ring=$(public_keyring)
release_of "$(channel SUNSHINE_REPO_URL)"
[[ $REL_TAG =~ ^repo-[0-9A-Za-z.]+$ ]] || die "cannot derive a family tag from $REL_TAG"
tag=repo-$repo-${REL_TAG#repo-}
case $repo in gentoo) tmpl=gentoo; name=sunshine-gentoo;; nix) tmpl=nix; name=sunshine-nix;; testing) tmpl=testing; name=sunshine-testing;; ferum) tmpl=ferum; name=sunshine-ferum;; sangvine) tmpl=sangvine; name=sunshine-sangvine;; esac
mkdir -p "$out"; out=$(cd "$out" && pwd)
[ -z "$(ls -A "$out")" ] || die "$out is not empty"
assets=$out/$tag; tree=$assets/$name
mkdir -p "$tree"
cp -r "$here/../repos/$tmpl/." "$tree/"
chmod -R u=rwX,go=rX "$tree"   # a checkout with a restrictive umask must not make an unreadable overlay (portage runs ebuilds as an unprivileged user)

# the public key as portage's sync-openpgp-key-path wants it: armored, the signing key only
armored() {
  local home; home=$(mktemp -d)
  gpg --homedir "$home" --batch --quiet --import "$ring" >/dev/null 2>&1 && gpg --homedir "$home" --batch --export --armor "$KEY"
  rm -rf "$home"
}
if [ -f "$tree/profiles/repo_name" ]; then
  [ "$(cat "$tree/profiles/repo_name")" = "$name" ] || die "repos/$tmpl/profiles/repo_name is not $name"
  key=$tree/sec-keys/openpgp-keys-sunshine/files/sunshine.asc
  mkdir -p "$(dirname "$key")"
  if [ "$repo" = gentoo ]; then armored > "$key"; grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$key" || die "could not export $KEY from $ring"; fi
  armored > "$assets/sunshine.asc"
fi

# a tarball for offline use and for the installers; the same file is what the signature covers
tarball=$name-${REL_TAG#repo-}.tar.xz
tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$assets" -cJf "$assets/$tarball" "$name"
sign_file "$assets/$tarball"

if [ $pacrepo = 1 ]; then
  work=$out/.work; mkdir -p "$work"
  shopt -s nullglob
  if [ -n "$packages" ]; then
    for p in "$packages"/*.pkg.tar.zst; do case $p in *-debug-*) ;; *) cp "$p" "$work/";; esac; done
  fi
  pkgs=("$work"/*.pkg.tar.zst)
  for p in "${pkgs[@]}"; do
    n=$(bsdtar -xOf "$p" .PKGINFO | sed -n 's/^pkgname = //p')
    case $repo in
      testing) desc=$(bsdtar -xOf "$p" .PKGINFO | sed -n 's/^pkgdesc = //p')
               [[ $desc == "[alpha]"* ]] || die "$(basename "$p"): the description must start with [alpha] (it is how every UI shows the stability); got '$desc'";;
      ferum)    [[ $n == *-rust || $n == sunshine-ferum-* || $n == sunshine-rust-* ]] || die "$n: a package of sunshine-ferum is named <tool>-rust, sunshine-ferum-* or sunshine-rust-*";;
      sangvine) [[ $n == *-blood || $n == sunshine-sangvine-* || $n == sunshine-blood-* ]] || die "$n: a package of sunshine-sangvine is named <tool>-blood, sunshine-sangvine-* or sunshine-blood-*";;
    esac
  done
  if [ -n "$stable" ] && [ ${#pkgs[@]} -gt 0 ]; then
    for p in "${pkgs[@]}"; do
      n=$(bsdtar -xOf "$p" .PKGINFO | sed -n 's/^pkgname = //p')
      for s in "$stable"/*.pkg.tar.zst; do
        [ "$(bsdtar -xOf "$s" .PKGINFO | sed -n 's/^pkgname = //p')" = "$n" ] && die "$n is also in the stable repository: a package of $name needs its own name (<tool>-rust, <tool>-blood, <tool>-cursedc)"
      done
    done
    "$here/check-overlap.py" "$stable"/*.pkg.tar.zst "${pkgs[@]}" || die "a package of $name owns files of a stable package"
  fi
  db=$work/$name.db.tar.gz; files=$work/$name.files.tar.gz
  if [ ${#pkgs[@]} -gt 0 ]; then
    for p in "${pkgs[@]}"; do sign_file "$p"; done
    (cd "$work" && repo-add -q $name.db.tar.gz ./*.pkg.tar.zst)
    cp "$work"/*.pkg.tar.zst "$work"/*.pkg.tar.zst.sig "$assets/"
  else
    tar -czf "$db" --files-from /dev/null; tar -czf "$files" --files-from /dev/null   # a valid, empty database: pacman -Sy works before the first alpha package exists
  fi
  sign_file "$db"; sign_file "$files"
  for kind in db files; do   # pacman asks for NAME.db / NAME.files; release assets cannot be links
    cp "$work/$name.$kind.tar.gz" "$assets/$name.$kind.tar.gz"; cp "$work/$name.$kind.tar.gz.sig" "$assets/$name.$kind.tar.gz.sig"
    cp "$work/$name.$kind.tar.gz" "$assets/$name.$kind"; cp "$work/$name.$kind.tar.gz.sig" "$assets/$name.$kind.sig"
  done
  rm -rf "$work"
fi

n=0
for sig in "$assets"/*.sig; do
  check_sig "$ring" "$KEY" "${sig%.sig}" "$sig" || die "verification failed: $sig"; n=$((n+1))
done
cat <<DONE

$tag ready in $assets, $n signatures verified with $KEY. Nothing was published.
  tree      $tree   (commit it with a signed commit, tag $tag, push: portage and nix read the git repository)
  tarball   $assets/$tarball (+ .sig)
DONE
[ $pacrepo = 0 ] || echo "  pacman    release $tag: upload every file of $assets except the tree directory"
