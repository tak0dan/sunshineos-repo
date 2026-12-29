# sunshine-gentoo (portage overlay)

The SunshineOS-specific tools for Gentoo bases (Midra), the Gentoo member of the Sunshine repository family.
Generated and signed by `scripts/release-family.sh --repo gentoo` of sunshineos-repo; do not edit a published copy by hand.
See docs/REPOSITORIES.md in the SunshineOS repository.

`/etc/portage/repos.conf/sunshine-gentoo.conf`:

```
[sunshine-gentoo]
location = /var/db/repos/sunshine-gentoo
sync-type = git
sync-uri = https://github.com/tak0dan/sunshine-repo-gentoo.git
sync-git-verify-commit-signature = yes
sync-openpgp-key-path = /usr/share/openpgp-keys/sunshine.asc
auto-sync = yes
```
