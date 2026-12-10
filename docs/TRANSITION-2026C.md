# Initial 2026-C repository publication

`repo-2026c` is a separate channel signed by
`3C3DAF1291CF343D16E2C11C606C659613D69B87`. The private keys for the old
channels are unavailable. Keep `repo`, `repo-2026`, and `tools-2026` unchanged.
An existing installation stays on its current channel. A statement signed only
by C cannot authorize C for a system that trusts only the old keys.

The reviewed `sunshine-keyring` package keeps the two old pins, adds C, and
selects `repo-2026c`. Ship it on new installation media. For an installed system,
the owner must explicitly verify C's complete fingerprint through an independent
trusted source before trusting C and installing that package. Do not silently
switch an old system's repository or turn off signature checks. Automatic
migration requires a statement or transition package signed by an already
trusted old key; this release cannot provide one.

On the signing host, after the package audit/install tests have passed, run:

```sh
SUNSHINE_KEYRING_SRC=/path/to/sunshine-keyring \
  scripts/publish-2026c.sh \
    --key-dir /path/to/2026c-gnupg \
    --packages /path/to/release-2026c/staging \
    --out /path/to/new-empty-output
```

This creates `new-empty-output/repo-2026c/` and publishes nothing. It requires the
reviewed keyring checkout to name the C channel, all three pins to match the public
keyring/trust list, and the staged `sunshine-keyring` package to ship those exact
files. It rejects duplicate package names and package file overlaps and requires
`sunshine-base`, `sunshine-keyring`, and `repo-keys`. These checks supplement the
separate clean-container dependency/install report; they do not prove that the
staged set can install or boot.

The script signs packages and both databases, creates a serial-1 `repo-keys`
statement listing all three pins with no revocations, signs a transition notice
and checksum manifest, and verifies all signatures with an isolated public
keyring. Its input packages are not modified. Passphrases use pinentry, or
`SUNSHINE_PASSPHRASE_FILE` for unattended signing.

To publish, run the same command with a **new empty output directory** and
`--publish`. The script uses `gh` to create a draft for the fixed repository
`tak0dan/sunshineos-repo` and fixed tag `repo-2026c`, uploads the complete result,
then makes the release visible as the final operation. It refuses to overwrite
an existing release, including a draft. An upload failure leaves an unpublished
draft: inspect it and remove it manually before restarting. No assets in an old
channel are replaced or removed. This script is for the initial C release;
subsequent updates need a separately reviewed publication procedure preserving
statement history.

The older `release-channels.sh` also handles the tools channel and
`publish-transition.sh` requires a historical private key. Neither is the C
publication procedure.

Rehearse without any real signing keys or network access:

```sh
docker run --rm --memory 768m --network none \
  -v /path/to/sunshineos-repo:/dist:ro \
  -v /path/to/sunshine-keyring:/keyring:ro \
  -v /path/to/repo-keys:/repo-keys:ro \
  -e KEYRING_SRC=/keyring -e REPOKEYS_SRC=/repo-keys \
  sunshineos-builder bash /dist/tests/publish-2026c.sh
```

The disposable container generates a test key, substitutes it in temporary
copies, tests real signatures and `repo-keys` statement validation, and removes
the key on exit. Only GitHub transport is simulated: it asserts C-only writes,
publication last, refusal to overwrite, and no publication after upload failure.
