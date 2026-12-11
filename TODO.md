# TODO

Status 2026-11-15: the conversion works end to end in a stock Arch container (`bootstrap.sh --loop --convert` -> exit 0, second run changes nothing). Done items are ticked; what is left: signing, `--dry-run` polish, VM test on a real Arch install, the converter living inside `sunshine-doctor`, the upgrade flow (3b), Garuda/Endeavour/Manjaro handling, docs.
Known: the doctor still has its own checks; `sunshine-converge` is the converger and will be merged into it.

Order matters: each stage works on its own and is tested in a throwaway Arch container / VM before the next.

## 0. Decisions still open
- [x] **Signing.** Packages and database are signed; keys, pins and channel addresses are the `sunshine-keyring` package, rotation is `repo-keys`.
      Until then the repo must not be advertised as safe for machines that matter.
- [ ] **Hosting limits.** GitHub release assets are limited to 2 GiB per file and the repo as a whole is not meant as a CDN.
      Check the total size of the package set; large packages (quickshell, ...) may need a second mirror.
- [ ] **Package set.** Which packages are "Sunshine" (Plasma + Hyprland payload + tools) and which are optional.
- [ ] **Kernel.** Keep the user's kernel (default) or replace it? Default: keep.

## 1. Repository
- [x] `scripts/build-repo.sh`: build every PKGBUILD in `packages/` in a clean container, `repo-add` into `sunshine.db`.
- [x] `scripts/publish.sh`: upload `*.pkg.tar.zst`, `sunshine.db`, `sunshine.files` to the `repo` release, replacing old versions
      (the db must always match the files that are there).
- [x] Test: a fresh `archlinux` container with only pacman can `pacman -Sy` and install a package from the repo.
- [x] Move the packages the ISO build already makes (`uni-pkg-git`, `sunshine-store`, `librepods`, ...) into this repo.

## 2. `sunshine-base` meta-package
- [x] `package-list/`: one list, read by the ISO build (`profile/packages.x86_64`) and by `sunshine-base` (`depends`).
- [x] Ship configs, hooks (`90-sunshine-nixos-grub.hook`, identity restore), scripts (`/usr/local/bin/sunshine-*` -> `/usr/bin`),
      os-release/issue/branding, default skel, service presets.
- [ ] Anything that must not overwrite a user's file goes through `backup=()` or is applied by the doctor only when absent.
- [ ] Decide what `sunshine-base` conflicts with (display manager choice, shells).

## 2b. Payload (Hyprland / end-4 dots and their packages)
- [x] Today the ISO build makes the payload with `tools/import-end4.sh` (dots, offline package repo) and `tools/build-venv.sh`
      (Python venv). Turn it into packages in this repo (`sunshine-hyprland`, `sunshine-hyprland-venv`) so an Arch machine
      gets it with `pacman -S`, no ISO needed.
- [x] The payload must be deployable per user on an existing system: dots go to `/usr/share/sunshine/hyprland`, a user's
      `~/.config` is only changed by `sunshine-hyprland-install` and only for files the user has not modified (backup first).
- [ ] Pin the payload's AUR-only dependencies (quickshell, microtex, bibata, icon font, ...) as built packages in the repo,
      so conversion never depends on the AUR being reachable or on a dependency that was removed there.
- [ ] Payload version recorded in `/usr/share/sunshine/payload-version`; the doctor compares it with the repo's.

## 3. Converging doctor (`sunshine-doctor --fix`)
- [x] Rewrite as a list of **checks with fixes** (data, not a long script): `check_x` returns ok/bad, `fix_x` is idempotent.
- [ ] Exit codes: 0 everything true, 1 something was fixed (run again), 2 something cannot be fixed automatically.
- [x] Pass 1 (pacman works): stale `db.lck`, keyring (`pacman-key --init/--populate`), mirrorlist, partial upgrade (`pacman -Syu`),
      broken db (`pacman -Dk`), missing `/var/lib/pacman/sync`.
- [x] Pass 2: write the `[sunshine]` section idempotently, import and sign the repo key.
- [x] Pass 3-5 as in the README table; `--convert` gate for bootloader/initramfs/os-release.
- [x] Converter options `--sun/--moons/--repos/--list-suns`, repository order via `sunshine-repo ensure`, replacement of `sunshine-app-*` wrappers
      (tests/test_converge_options.py, stubs only). Unverified: a real pacman run (VM/container).
- [ ] Converter: `sunshine-base` should depend on `sunshine-starmap` (the converter installs it on demand for `--sun`) or ship `sunshine-flavor`.
- [x] `--dry-run` prints the plan (`would:` lines; covers the new steps); `--loop` repeats until exit 0 or no progress (guard against endless loops: stop when two
      passes in a row fix the same thing).
- [x] A standalone bootstrap one-liner for a machine that has no doctor yet:
      `curl -fsSL .../bootstrap.sh | sudo sh` (adds the repo, installs `sunshine-base`, runs the doctor). Needs only pacman + curl.
- [ ] Update `sunshine-update` (system update tool) to run the doctor and pull missing assets after `pacman -Syu`.

## 3b. System upgrade on the repos
- [ ] `sunshine-update` = one command: (1) doctor pass 1 (pacman healthy), (2) `pacman -Syu` including `[sunshine]`
      (so `sunshine-base`, the payload and the store update together with Arch), (3) other sources through UNI: AUR, Flatpak,
      AppImage, Nix profile, (4) pull missing assets from the assets repo, (5) post-upgrade hooks: identity restore, initramfs/GRUB
      (+ NixOS entry), snapshot before and after.
- [ ] Partial-upgrade protection: refuse `pacman -Sy <pkg>` style installs from the store/UNI; always `-Syu`.
- [ ] Order guarantee: `[sunshine]` packages are built against the current Arch repos; the release job rebuilds them when
      Arch bumps a library they link to (soname bumps), and the doctor reports "repo behind Arch" instead of upgrading into a
      broken state.
- [ ] Rollback: snapper snapshot pre-upgrade, `sunshine-update --rollback`.
- [ ] Declarative layer: `/etc/sunshine/system.toml` (services, Nix-managed packages); the update applies it after the upgrade.

## 4. Test matrix
- [x] Container: stock Arch -> loop `--fix` -> becomes Sunshine (identity, packages, services present).
- [ ] Container: broken Arch (stale lock, empty keyring, no mirrorlist, half-upgraded) -> converges.
- [ ] VM: real Arch install (UEFI and BIOS) -> `--convert` -> reboot -> Plasma/Hyprland session starts (use `test/smoke.sh`).
- [ ] Upgrade: an old converged image + new repo state -> `sunshine-update` -> everything still boots and passes the smoke test.
- [x] Idempotence: running the doctor on a finished system changes nothing and exits 0.
- [x] Derivatives: Garuda/EndeavourOS/Manjaro and any other source with corroborating `ID_LIKE=arch` are classified from observed lineage instead of a name allowlist (conditional), and SteamOS/Steam Deck are refused because their root is image-managed. Shipped in `sunshine-evolution` 1.1.1 (`development` branch, commit `47fd883`, tag `v1.1.1`; packaged on `Development_Anesthesia` in `5bb4473`).
- [ ] Derivatives: reconcile their repository configuration explicitly (their repos can conflict with ours) before the first full upgrade.

## 5. Docs
- [ ] Install page on the project website ("Already on Arch?").
- [ ] What is changed on the machine, how to undo it (`--convert` creates a snapshot first when snapper/btrfs is present).

- [ ] Unified signing key: the repository now pins two keys (old E748DE96, new 79E9CC87 created 2026-12-09); retire one (import the old private key, or a key statement signed by it). Publish the signed repository only after existing systems can get sunshine-keyring 2026.12.02. See SunshineOS docs/ROADMAP.md.

## Open as of 2026-12-11 (from the ISO 1.15 test run; verify each item before changing anything)
- [ ] Add the illogical-impulse packages that are missing from the channel (microtex, bibata cursor) or document where they come from.
- [ ] Publishing: a script that compares every package in the ISO list with the channel and the AUR and reports which are newer or missing (do this as a check, not an automatic upload).
- [ ] Channel size: watch the 2 GiB per asset limit; document the second-mirror plan.
- [ ] README: describe update-3 contents and how clients verify the signature.
