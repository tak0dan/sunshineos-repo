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

## The other members of the repository family

`[sunshine]` (release `repo-2026d`) is the Arch member, `sunshine-repo`. The family also has `sunshine-repo-gentoo` (portage overlay), `sunshine-repo-nix` (nix overlay and flake) the opt-in pacman repositories `sunshine-ferum` (Rust tools, section `[sunshine-ferum]`, tag `repo-ferum-<suffix>`) and `sunshine-sangvine` (Blood tools, `[sunshine-sangvine]`, tag `repo-sangvine-<suffix>`), and the opt-in alpha channel `sunshine-repo-testing` (pacman `[sunshine-testing]`, overlay and flake, all bases). Design and trust model: `docs/REPOSITORIES.md` in the SunshineOS repository.

```
scripts/release-channels.sh --repo gentoo|nix|testing|ferum|sangvine --key-dir KEYS --out OUT [--packages ALPHA_PKGS --stable-packages STABLE_PKGS]
```

It calls `scripts/release-family.sh`, which copies the template of `repos/<gentoo|nix|testing|ferum|sangvine>`, exports the public key for portage, signs a tarball (and, for testing, the pacman packages and database) with the pinned key, and verifies every signature. It publishes nothing. Testing packages must start their description with `[alpha]`; ferum packages are named `<tool>-rust` or `sunshine-ferum-*`, sangvine packages `<tool>-blood` or `sunshine-sangvine-*`; all of them and may not reuse a stable package's name or files. Tests: `tests/test_release_family.py` (needs the sunshine-keyring checkout, gpg, bsdtar, repo-add). Status: skeleton; the ebuild and nix files were checked only as described in `docs/RELEASING.md` of SunshineOS.

## How an Arch system becomes Sunshine OS

```sh
curl -fsSL https://raw.githubusercontent.com/tak0dan/sunshineos-repo/main/bootstrap.sh | sudo sh -s -- --loop --convert
```

`sunshine-converge` compares the machine with the desired state and repairs one thing at a time. Every step is idempotent, so running it in a loop
until it exits 0 converges any supported Arch system, even a broken one that has only pacman.
It takes everything from the signed packages (`sunshine-base` and the packages it depends on); the only files of its own are the converter, the
payload applier, the SDDM helper and the wrapper migration, which `sunshine-base` ships too. `SUNSHINE_CONVERGE_REF=<tag or commit> sh bootstrap.sh`
pins the converter itself.

| Pass | What it makes true | Needs |
|------|--------------------|-------|
| 0 (`--convert`) | the system is supported, 5 GiB are free, the boot loader is recognised; the state before the first change is recorded in `/var/lib/sunshine/pre-conversion` | |
| 1 | pacman works: no stale lock, keyring and its local signing key initialised, mirrors answer | pacman |
| 2 | the channel is chosen, the pinned signing key is verified and trusted, then `[sunshine]` is put last in `pacman.conf` (`PackageRequired DatabaseOptional`, the same as the ISO); if the database sync fails `pacman.conf` is put back | network |
| 3 | the system is upgraded (never a partial upgrade), `sunshine-base` is installed | the repo from pass 2 |
| 4 | the package lists (`/usr/share/sunshine/package-lists`, from `sunshine-base`), the Hyprland payload, old `sunshine-app-*` wrappers replaced, optional repositories, the sun and moons; 4e: the care framework (below) | `sunshine-base` |
| 5-7 (`--convert`) | identity (`os-release`, `issue`), services and timers, the Sunshine SDDM login theme, the GRUB menu | all above |

### Supported systems

| System | Result |
|---|---|
| Arch Linux, EndeavourOS, CachyOS | converted |
| Garuda and other `ID_LIKE=arch` systems | only with `--force-derivative` (their repositories can conflict with Sunshine's) |
| Manjaro (and BigLinux), SteamOS, Artix and other systems without systemd, anything not Arch based | refused with the reason; nothing is changed |
| GRUB | the menu is rebuilt: new menu made in a temporary file, `grub-script-check`, backup `grub.cfg.pre-sunshine`; if the new menu would lose entries of other systems (Windows, other Linux; os-prober) it is not installed and you are told what to enable |
| systemd-boot, rEFInd, unknown boot loaders | left alone, with a note (Sunshine's own boot menu entries exist for GRUB only); `--no-boot` does the same on GRUB |
| Secure Boot | not touched: kernel, boot loader and their signatures stay yours |
| btrfs root | the btrfs maintenance timers are enabled (the ISO does the same); ext4 and others need nothing |

### The channel and the key

The signed channels are `repo-2026d` (packages) and `tools-2026d` (tools), key `D529E172B85954614BE625CDA74372511A583EBA` (2026-D).
The converter pins only that fingerprint. The address is chosen in this order: `--repo-url`, the installed `channels.conf` of `sunshine-keyring`,
the newest `repo-YYYYx` release of this repository, `SUNSHINE_REPO_MIRRORS`, the pinned default; the first one that answers and whose published
key file holds the pinned key wins (others are skipped with a message). No second public mirror exists yet. Packages are always checked
(`PackageRequired`); the key is never trusted without the fingerprint.

### Before the first change, and undo

Before anything is changed, `/var/lib/sunshine/pre-conversion` receives `os-release`, `pacman.conf`, the mirrorlist, `/etc/default/grub`, `grub.cfg`,
`fstab`, the SDDM drop-ins, the package lists, the login-manager link and (when snapper is set up for `/`) a root snapshot. `sudo sunshine-converge --undo`
puts the files back (the GRUB menu only if it passes `grub-script-check`), undoes the login theme and turns off the units converge turned on.
It removes no package and no file of yours.

### The care framework (step 4e)

When the installed packages carry them: `sunshine-care` is installed, `sunshine-selfheal verify` must exit 0 (otherwise `repair` runs, then verify
again), `sunshine-care check` must be clean, and with `--convert` the care, health and update-notifier units are enabled. What the installed
packages do not ship yet is reported (`·` lines), never faked.

Rules: it never removes your packages or your files; it does not touch the bootloader or partitions unless `--convert` is given; each pass prints
what it changed, and a pass that changes nothing means "done". Exit status: 0 done, 1 something changed, 2 something needs you.

### Verified, and not

See [TODO.md](TODO.md) (section "Verification status").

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
