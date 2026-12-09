# sunshineos-repo

The pacman repository and the "convert any Arch system" plan for [Sunshine OS](https://github.com/tak0dan/SunshineOS).

Packages are published as assets of a GitHub Release (`repo-2026`), signed with the 2026 repository key
(`E748 DE96 A523 3ECC EA29 1583 D396 7EB8 6305 09CB`). `bootstrap.sh` trusts that key and adds the repository:

```ini
# /etc/pacman.conf
[sunshine]
SigLevel = PackageRequired DatabaseOptional
Server = https://github.com/tak0dan/sunshineos-repo/releases/download/repo-2026
```

The release can be older than the recipes in this branch: a recipe change reaches users only with the next publish.
`windfall` and `librepods` are optional and not on the Sunshine OS ISO; install them from this repository.
`bootstrap.sh` downloads `sunshine-converge` from the `main` branch, so the one-liner follows the 2026 channel only when
`main` carries these sources.

The release `repo` belongs to systems installed with the earlier key. It stays as it is; those systems move over
through one transition update published there (`scripts/publish-transition.sh`, on the machine with the old key).

## Packaging policy

Upstream-first: packages that exist upstream keep their upstream names, `sunshine-*` is only for Sunshine-specific tools, and `[sunshine]`
is the last repository in `pacman.conf` (after core, extra, multilib and chaotic-aur). The old `sunshine-app-*` wrapper packages are gone:
an app is its upstream package (the app catalogue of SunshineOS says which). Editions and moons (`sunshine-edition-*`, `sunshine-moon-*`),
the star map and the other packages built by the ISO build (`SunshineOS/repo`) are added to the repository by `scripts/build-repo.sh`.

## Releasing

```sh
scripts/build-repo.sh /path/to/SunshineOS                       # out/repo, unsigned
scripts/release-channels.sh --key-dir KEYDIR --src /path/to/SunshineOS --out dist
scripts/publish.sh dist/repo-2026                               # the repository
/path/to/SunshineOS/tools/publish-tools.sh --publish dist/tools-2026
```

The release scripts read addresses, pins and public keys from a checkout of `sunshine-keyring`
(`SUNSHINE_KEYRING_SRC`, default `../../newpkgs/sunshine-keyring`). `scripts/check-channels.sh` checks that the
few files that must repeat those values still agree.

pacman follows the release redirects, so `pacman -Sy sunshine-base` works like with any other repository.

## How an Arch system becomes Sunshine OS

`sunshine-doctor --fix` compares the machine with a desired state and repairs one thing at a time. Every step is
idempotent, so running it in a loop until it exits 0 converges any Arch system, even a broken one that has only
pacman (the same idea as `garuda-health --fix`).

| Pass | What it makes true | Needs |
|------|--------------------|-------|
| 1 | pacman works: no stale lock, keyring initialised, mirrors answer, no half-finished upgrade | pacman |
| 2 | the `[sunshine]` repository and its key are in `pacman.conf` | pacman |
| 3 | `sunshine-base` is installed (a meta-package that pulls the whole package set) | the repo from pass 2 |
| 4 | configs, hooks, scripts and the store are in place; services enabled | `sunshine-base` |
| 5 | identity (`os-release`, `issue`, branding) restored; initramfs and GRUB menu rebuilt (including the NixOS entry) | all above |

Rules: it never removes your packages or your files; it does not touch the bootloader or partitions unless
`--convert` is given; each pass prints what it changed, and a pass that changes nothing means "done".

With `--convert` it also selects the Sunshine SDDM login theme in `/etc/sddm.conf.d/zz-sunshine-theme.conf`. That drop-in
sets only `[Theme] Current=sunshine`; autologin, session choices and other keys stay where they are. A different theme that was
chosen before is backed up as `<file>.pre-sunshine`. To put the old login screen back: `sudo sunshine-sddm-theme undo`.

## Layout

```
packages/      PKGBUILDs of everything that is not in the official repos (sunshine-base, sunshine-update, sunshine-store, ...)
package-list/  package lists (desktop, Hyprland)
scripts/       build-repo.sh (build), release-channels.sh (sign), publish.sh (upload), checks and release tests
overlay/       files shipped by sunshine-base, including sunshine-converge
tests/         tests
TODO.md        steps and open decisions
```

`sunshine-update` is the dedicated package that owns `/usr/bin/sunshine-update` and ships the
Evolution Engine; `sunshine-base` keeps the update helpers/notifier but no longer installs that
entry point.

See [TODO.md](TODO.md).

## Licence

Code: GPL-3.0-or-later, see [LICENSE](LICENSE). Third-party packages keep their own licences.
