# shellcheck shell=bash
# Sourced by publish.sh: checks a published release against the local ASSETS_DIR by content, not by name.
# GitHub reports a sha256 digest for every asset; a file that is missing or whose digest differs from the local file is uploaded again
# (only those files, at most SUNSHINE_VERIFY_TRIES tries). The sunshine.db signature is also checked with the published keyring.
# needs: gh, sha256sum, and REL_TAG / REL_REPO set (release_of).

# asset_problems DIR: one line per file of DIR that the release lacks or holds with other content
asset_problems() {
  local dir=$1 id remote f name want have
  id=$(gh api "repos/$REL_REPO/releases/tags/$REL_TAG" --jq .id) || return 2
  remote=$(gh api --paginate "repos/$REL_REPO/releases/$id/assets?per_page=100" --jq '.[] | "\(.name) \(.digest // "")"') || return 2
  for f in "$dir"/*; do
    [ -f "$f" ] || continue
    name=$(basename "$f")
    have=$(awk -v n="$name" '$1 == n {print $2; found=1} END {if (!found) print "-"}' <<<"$remote")
    if [ "$have" = - ]; then echo "$name missing"; continue; fi
    want=sha256:$(sha256sum "$f" | awk '{print $1}')
    if [ -z "$have" ]; then echo "$name unverifiable (GitHub reports no digest)"
    elif [ "$have" != "$want" ]; then echo "$name digest-differs"; fi
  done
}

# db_signature_ok DIR: sunshine.db.sig verifies with the keyring published next to it; true when there is no keyring to check with
db_signature_ok() {
  local dir=$1 home rc=0
  [ -f "$dir/sunshine.gpg" ] && [ -f "$dir/sunshine.db" ] && [ -f "$dir/sunshine.db.sig" ] || return 0
  home=$(mktemp -d); chmod 700 "$home"
  { gpg --homedir "$home" --batch --import "$dir/sunshine.gpg" && gpg --homedir "$home" --batch --verify "$dir/sunshine.db.sig" "$dir/sunshine.db"; } >/dev/null 2>&1 || rc=1
  gpgconf --homedir "$home" --kill all 2>/dev/null || true
  rm -rf "$home"; return $rc
}

# verify_assets DIR: 0 when every file matches, else uploads again what differs (never deletes) and fails with the list that remains
verify_assets() {
  local dir=$1 tries=${SUNSHINE_VERIFY_TRIES:-3} n=0 problems line
  local -a names rest
  while :; do
    problems=$(asset_problems "$dir") || { echo "error: could not read the asset list of $REL_TAG from GitHub" >&2; return 1; }
    [ -n "$problems" ] || break
    if [ "$n" -ge "$tries" ]; then
      echo "error: these files of $REL_TAG are not what $dir holds:" >&2
      sed 's/^/  /' <<<"$problems" >&2
      echo "run scripts/publish.sh --verify-only $dir to try again" >&2
      return 1
    fi
    n=$((n + 1)); names=(); rest=()
    while read -r line; do
      [ -n "$line" ] || continue
      case ${line%% *} in sunshine.db|sunshine.db.sig) rest+=("$dir/${line%% *}") ;; *) names+=("$dir/${line%% *}") ;; esac
    done <<<"$problems"
    echo "verify: $(grep -c . <<<"$problems") file(s) to upload again (try $n of $tries)"
    sleep "${SUNSHINE_VERIFY_SLEEP:-5}"
    [ ${#names[@]} = 0 ] || gh release upload "$REL_TAG" "${names[@]}" --repo "$REL_REPO" --clobber || echo "warning: upload failed, will check again" >&2
    # the database goes last, as in a normal publish
    [ ${#rest[@]} = 0 ] || gh release upload "$REL_TAG" "${rest[@]}" --repo "$REL_REPO" --clobber || echo "warning: database upload failed, will check again" >&2
  done
  db_signature_ok "$dir" || { echo "error: sunshine.db.sig does not verify sunshine.db with the published keyring (sunshine.gpg)" >&2; return 1; }
  echo "verified: every file of $dir matches the release by sha256"
}
