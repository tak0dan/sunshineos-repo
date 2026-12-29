# sunshine-testing (ALPHA, all bases)

One tree, three package managers: this directory is a portage overlay (`sunshine-testing`) and a nix flake/overlay at once; the
pacman part is the release `repo-testing-<suffix>` of the same repository (`[sunshine-testing]`, enabled with `sunshine-repo testing enable`).
Everything here is alpha, never enabled by default, never part of an ISO package list. Packages are named `<tool>-blood` or `<tool>-cursedc`
or carry `[alpha]` at the start of their description. See docs/REPOSITORIES.md in the SunshineOS repository.
