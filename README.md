[English](README.md) | [Українська](README.uk.md) | [Español](README.es.md) | [Français](README.fr.md)

# sunshineos-repo

The pacman repository and the "convert any Arch system" plan for [Sunshine OS](https://github.com/tak0dan/SunshineOS).

The new package channel is `repo-2026d`, signed by 2026-D (`D529E172B85954614BE625CDA74372511A583EBA`). Its first key statement revokes the lost 2026-C key. The previous `repo-2026c` release remains unchanged. `bootstrap.sh` trusts the new key and adds the repository:

```ini
# /etc/pacman.conf
[sunshine]
SigLevel = PackageRequired DatabaseOptional
Server = https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026d
```

The release can be older than the recipes in this branch: a recipe change reaches users only with the next publish.
`windfall` and `librepods` are optional and not on the Sunshine OS ISO; install them from this repository.
`bootstrap.sh` downloads `sunshine-converge` from the `main` branch, so the one-liner follows the 2026 channel only when
`main` carries these sources.

The existing `repo-2026c` release stays unchanged. Systems on it cannot move to `repo-2026d` through an authenticated update because the 2026-C signing passphrase is unavailable.

## Packaging policy

Upstream-first: packages that exist upstream keep their upstream names, `sunshine-*` is only for Sunshine-specific tools, and `[sunshine]`
is the last repository in `pacman.conf` (after core, extra, multilib and chaotic-aur). The old `sunshine-app-*` wrapper packages are gone:
an app is its upstream package (the app catalogue of SunshineOS says which). Editions and moons (`sunshine-edition-*`, `sunshine-moon-*`),
the star map and the other packages built by the ISO build (`SunshineOS/repo`) are added to the repository by `scripts/build-repo.sh`.

## Releasing

The next package set uses the separate `repo-2026d` channel and the 2026-D key.
Keep the published `repo`, `repo-2026`, and `repo-2026c` channels untouched. Use
`scripts/release-channels.sh` to sign the complete package set and the new tools
channel; the 2026-D statement records revocation of 2026-C:

```sh
repo-keys statement new --name sunshine --dir STATEMENT_DIR \
  --sign-with D529E172B85954614BE625CDA74372511A583EBA \
  --valid D529E172B85954614BE625CDA74372511A583EBA \
  --revoke 3C3DAF1291CF343D16E2C11C606C659613D69B87 \
  --gnupghome KEYDIR
SUNSHINE_KEYRING_SRC=/path/to/sunshine-keyring scripts/release-channels.sh \
  --key-dir KEYDIR --src /path/to/SunshineOS --packages /path/to/SunshineOS/repo \
  --statement-dir STATEMENT_DIR --out NEW_EMPTY_DIR
scripts/publish.sh NEW_EMPTY_DIR/repo-2026d
/path/to/SunshineOS/tools/publish-tools.sh --publish NEW_EMPTY_DIR/tools-2026d
```

The release scripts read addresses, pins and public keys from a checkout of `sunshine-keyring`
(`SUNSHINE_KEYRING_SRC`, default `../../newpkgs/sunshine-keyring`; for `check-channels.sh` also a `repo-keys` checkout, `SUNSHINE_REPO_KEYS_SRC`, default `../repo-keys`). `scripts/check-channels.sh` checks that the
few files that must repeat those values still agree.

pacman follows the release redirects, so `pacman -Sy sunshine-base` works like with any other repository.

## How an Arch system becomes Sunshine OS

`sunshine-doctor --fix` compares the machine with a desired state and repairs one thing at a time. Every step is
idempotent, so running it in a loop until it exits 0 converges any Arch system, even a broken one that has only
pacman (the same idea as `garuda-health --fix`).

| Pass | What it makes true | Needs |
|------|--------------------|-------|
| 1 | pacman works: no stale lock, keyring initialised, mirrors answer, no half-finished upgrade | pacman |
| 2 | the signing key is verified first, then the repositories are put in order in `pacman.conf`: core, extra, multilib, chaotic-aur, optional repositories, `[sunshine]` last (`sunshine-repo ensure`); if the database sync fails `pacman.conf` is restored | pacman |
| 3 | `sunshine-base` (and `sunshine-update`) are installed from `[sunshine]` like any package | the repo from pass 2 |
| 4 | configs, hooks, scripts and the store are in place; services enabled; old `sunshine-app-*` wrappers replaced (4b), optional repositories (4c) and the sun with its moons (4d) applied when asked | `sunshine-base` |
| 5 | identity (`os-release`, `issue`, branding) restored; initramfs and GRUB menu rebuilt (including the NixOS entry) | all above |

Rules: it never removes your packages or your files; it does not touch the bootloader or partitions unless
`--convert` is given; each pass prints what it changed, and a pass that changes nothing means "done".

### Options

```sh
sunshine-converge --list-suns                         # the suns (editions) with their moons, and the optional repositories
sunshine-converge --loop --sun betelgeuse --moons io,titan --repos cachyos
sunshine-converge --dry-run --sun capella             # only says what would change
```

- `--sun NAME` and `--moons a,b,c`: once the base is converged, `sunshine-flavor apply NAME --moons a,b,c --online` is run (`sunshine-starmap`
  is installed first if needed). Moons belong to a sun, so `--moons` needs `--sun`. Applying again does nothing when the choice is already recorded.
- `--repos cachyos,athena,garuda,steamos`: after the base is installed, `sunshine-repos enable NAME` for each (default: none). The tool checks
  the repository key against a pinned fingerprint before `pacman.conf` is changed; `[sunshine]` stays last.
- Unknown suns, moons or repository names are refused with exit status 2 before anything is changed (the live data of `sunshine-flavor` and
  `repos.toml` is used when installed, otherwise a built-in list; it is checked again before applying).
- `sunshine-app-*` wrapper packages left from older systems are replaced: the upstream packages they depended on stay (marked as explicitly
  installed), only the wrapper is removed with `pacman -Rdd`. A package that is not named `sunshine-app-*`, or that ships a program of its own, is never touched.

Tests may point the converter at stubs: `SUNSHINE_PACMAN_CONF`, `SUNSHINE_OS_RELEASE`, `SUNSHINE_STATE`, `SUNSHINE_REPO_TOOL`, `SUNSHINE_REPOS_TOOL`,
`SUNSHINE_FLAVOR_TOOL`, `SUNSHINE_REPOS_DATA`, `SUNSHINE_PACKAGE_LISTS`, `SUNSHINE_CONVERGE_TMP` (defaults are the real system paths; `--root DIR` moves them under DIR).

With `--convert` it also selects the Sunshine SDDM login theme in `/etc/sddm.conf.d/zz-sunshine-theme.conf`. That drop-in
sets only `[Theme] Current=sunshine`; autologin, session choices and other keys stay where they are. A different theme that was
chosen before is backed up as `<file>.pre-sunshine`. To put the old login screen back: `sudo sunshine-sddm-theme undo`.

## Layout

```
packages/      PKGBUILDs of everything that is not in the official repos (sunshine-base, sunshine-update, sunshine-store, ...)
package-list/  package lists (desktop, Hyprland)
scripts/       build-repo.sh (build), release-channels.sh (sign), publish.sh (upload), checks and release tests
overlay/       files shipped by sunshine-base, including sunshine-converge
tests/         tests (`python3 -m unittest discover tests`)
TODO.md        steps and open decisions
```

`sunshine-update` is the dedicated package that owns `/usr/bin/sunshine-update` and ships the
Evolution Engine; `sunshine-base` keeps the update helpers/notifier but no longer installs that
entry point.

See [TODO.md](TODO.md).

## Licence

Code: GPL-3.0-or-later, see [LICENSE](LICENSE). Third-party packages keep their own licences.
