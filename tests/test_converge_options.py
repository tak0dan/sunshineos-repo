#!/usr/bin/env python3
"""sunshine-converge: --sun/--moons/--repos/--list-suns, repository order, sunshine-app-* wrapper replacement, early rejection of bad options.
Everything runs against stubs (pacman, pacman-key, gpg, sunshine-repo, sunshine-repos, sunshine-flavor) in a temp dir and a fake root."""
import os
import pathlib
import shutil
import stat
import subprocess
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
CONVERGE = REPO / "overlay/usr/bin/sunshine-converge"

PACMAN = r'''#!/usr/bin/env bash
F=$FAKE; echo "pacman $*" >> $F/calls
args=(); for a in "$@"; do case "$a" in --noconfirm|--disable-download-timeout) ;; *) args+=("$a");; esac; done
set -- "${args[@]}"
case "$1" in
  -Qq) if [ -n "${2:-}" ]; then grep -qx "$2" $F/installed; else cat $F/installed; fi;;
  -Qqg) exit 1;;
  -Qu) ;;
  -Q) grep -qx "$2" $F/installed && echo "$2 1.0-1" || exit 1;;
  -Qi) [ -f $F/deps/$2 ] && echo "Depends On      : $(cat $F/deps/$2)";;
  -Ql) [ -f $F/files/$2 ] && sed "s|^|$2 |" $F/files/$2 || echo "$2 /usr/share/doc/$2/x";;
  -Sy) if [ -e $F/syncfail ]; then echo "error: failed retrieving file" >&2; exit 1; fi;;
  -Sl) echo "sunshine sunshine-base 1.0-1";;
  -Su) ;;
  -D) ;;
  -Rdd) grep -vx "$2" $F/installed > $F/installed.new; mv $F/installed.new $F/installed;;
  -S) shift; [ "$1" = --needed ] && shift; for p in "$@"; do grep -qx "$p" $F/installed || echo "$p" >> $F/installed; done
      [ -e $F/starmap ] && for p in "$@"; do [ "$p" = sunshine-starmap ] && cp $F/flavor-stub $BIN/sunshine-flavor && chmod +x $BIN/sunshine-flavor; done; true;;
esac
'''
KEY = '#!/bin/sh\necho "$0 $*" >> $FAKE/calls\ncase "$1" in --list-keys) echo "uid Arch Linux";; esac\nexit 0\n'
GPG = '#!/bin/sh\necho "pub:f:255:22:D3967EB8630509CB:1:::-:::scESC:"\n'
# the repository tool: the order is core, extra, multilib, chaotic-aur, optional ones, [sunshine] last
REPOTOOL = r'''#!/usr/bin/env bash
echo "sunshine-repo $*" >> $FAKE/calls
C=$SUNSHINE_PACMAN_CONF
last() { awk '/^\[/ && $0!="[options]"{l=$0} END{print l}' $C; }
case "$1" in
  check) [ "$(last)" = "[sunshine]" ];;
  ensure)
    python3 - "$C" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
m = re.search(r"\n?\[sunshine\]\n(?:[^\[\n][^\n]*\n)*", s)
blk = m.group(0).strip("\n") + "\n" if m else "[sunshine]\nSigLevel = PackageRequired DatabaseOptional\nServer = https://example.invalid/r\n"
s = s.replace(m.group(0), "", 1) if m else s
for r in ("multilib", "chaotic-aur"):
    if f"[{r}]" not in s: s = s.rstrip("\n") + f"\n\n[{r}]\nInclude = /etc/pacman.d/mirrorlist\n"
open(p, "w").write(s.rstrip("\n") + "\n\n" + blk)
PY
    ;;
esac
'''
REPOSTOOL = r'''#!/usr/bin/env bash
echo "sunshine-repos $*" >> $FAKE/calls
[ "$1" = enable ] || exit 2
C=$SUNSHINE_PACMAN_CONF
if grep -q "^\[$2\]" $C; then echo "$2 is already enabled."; exit 0; fi
[ -e $FAKE/reposfail ] && { echo "key check failed" >&2; exit 1; }
python3 - "$C" "$2" <<'PY'
import sys
p, n = sys.argv[1:3]; s = open(p).read(); i = s.index("[sunshine]")
open(p, "w").write(s[:i] + f"[{n}]\nInclude = /etc/pacman.d/{n}-mirrorlist\n\n" + s[i:])
PY
echo "$2 enabled ($2)."
'''
FLAVOR = r'''#!/usr/bin/env bash
echo "sunshine-flavor $*" >> $FAKE/calls
S=$SUNSHINE_STATE
case "$1" in
  list) echo "  sol        Sol        Default"; echo "  betelgeuse Betelgeuse SteamOS style  [2 moons]"; echo "  vega       Vega       (future release) soon";;
  moons) [ "$2" = betelgeuse ] && { echo "  io         Io         games"; echo "  luna       Luna       work"; };;
  apply) mkdir -p $S; echo "$2" > $S/flavor; : > $S/moons
         [ "$3" = --moons ] && echo "$4" | tr , '\n' > $S/moons; echo "flavor: $2";;
esac
'''

CONF = "[options]\nHoldPkg = pacman\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[extra]\nInclude = /etc/pacman.d/mirrorlist\n"


def sections(conf):
    return [l.strip()[1:-1] for l in conf.splitlines() if l.startswith("[") and l.strip() != "[options]"]


class Converge(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        t = self.tmp
        self.fake, self.bin, self.root = t / "fake", t / "bin", t / "root"
        for d in (self.fake / "deps", self.fake / "files", self.bin, self.root / "etc/pacman.d", self.root / "var/lib/sunshine"):
            d.mkdir(parents=True)
        (self.fake / "installed").write_text("bash\n")
        (self.fake / "calls").write_text("")
        (self.root / "etc/os-release").write_text("ID=arch\nPRETTY_NAME=Arch\n")
        (self.root / "etc/arch-release").write_text("")
        (self.root / "etc/pacman.d/mirrorlist").write_text("Server = https://m.invalid/$repo\n")
        self.conf = self.root / "etc/pacman.conf"
        self.conf.write_text(CONF)
        for name, body in (("pacman", PACMAN), ("pacman-key", KEY), ("gpg", GPG)):
            self.script(self.bin / name, body)
        self.script(self.fake / "flavor-stub", FLAVOR)
        self.env = {**os.environ, "PATH": f"{self.bin}:{os.environ['PATH']}", "FAKE": str(self.fake), "BIN": str(self.bin),
                    "SUNSHINE_PACMAN_CONF": str(self.conf), "SUNSHINE_STATE": str(self.root / "var/lib/sunshine"),
                    "SUNSHINE_CONVERGE_TMP": str(t), "SUNSHINE_REPO_URL": "https://example.invalid/r",
                    "SUNSHINE_REPOS_DATA": str(t / "none.toml"),
                    "SUNSHINE_FLAVOR_TOOL": str(t / "absent"), "SUNSHINE_REPO_TOOL": str(t / "absent"), "SUNSHINE_REPOS_TOOL": str(t / "absent")}

    def script(self, path, body):
        path.write_text(body)
        path.chmod(path.stat().st_mode | stat.S_IXUSR)

    def with_tools(self, repo=True, repos=True, flavor=True):
        for key, name, body, on in (("SUNSHINE_REPO_TOOL", "sunshine-repo", REPOTOOL, repo), ("SUNSHINE_REPOS_TOOL", "sunshine-repos", REPOSTOOL, repos),
                                    ("SUNSHINE_FLAVOR_TOOL", "sunshine-flavor", FLAVOR, flavor)):
            if on:
                self.script(self.bin / name, body)
                self.env[key] = str(self.bin / name)

    def run_converge(self, *args, loop=True):
        a = ["bash", str(CONVERGE), "--root", str(self.root), "--no-hyprland", *(["--loop"] if loop else []), *args]
        return subprocess.run(a, capture_output=True, text=True, timeout=60, env=self.env)

    def calls(self):
        return (self.fake / "calls").read_text().replace(" --noconfirm", "").replace(" --disable-download-timeout", "")

    def installed(self):
        return (self.fake / "installed").read_text().split()

    # ---- rejection happens before anything is touched
    def test_invalid_options_are_rejected_before_any_change(self):
        before = self.conf.read_text()
        for args, word in ((["--sun", "nosuchsun"], "unknown sun"), (["--sun", "Bad Sun"], "invalid sun"),
                           (["--sun", "betelgeuse", "--moons", "io,bogus"], "unknown moon"), (["--sun", "sol", "--moons", "io"], "unknown moon"),
                           (["--moons", "io"], "needs --sun"), (["--repos", "cachyos,nonsense"], "unknown repository"),
                           (["--repos", "cachyos;rm"], "invalid repository"), (["--sun", "betelgeuse", "--moons", "io,$(id)"], "invalid moon")):
            r = self.run_converge(*args)
            self.assertEqual(r.returncode, 2, (args, r.stdout, r.stderr))
            self.assertIn(word, r.stderr)
            self.assertEqual(self.conf.read_text(), before)
            self.assertEqual(self.calls(), "", args)

    def test_unknown_names_against_the_live_tools_are_rejected_too(self):
        self.with_tools()
        (self.tmp / "none.toml").write_text('[[repo]]\nid = "cachyos"\n')
        for args, word in ((["--sun", "vega"], "unknown sun"), (["--sun", "betelgeuse", "--moons", "titan"], "unknown moon"),
                           (["--repos", "athena"], "unknown repository")):
            r = self.run_converge(*args)
            self.assertEqual(r.returncode, 2, (args, r.stdout, r.stderr))
            self.assertIn(word, r.stderr)
        self.assertNotIn("pacman ", self.calls())

    def test_list_suns(self):
        r = self.run_converge("--list-suns", loop=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        for word in ("betelgeuse", "moon: io", "moon: antares", "sirius", "cachyos"):
            self.assertIn(word, r.stdout)
        self.assertEqual(self.calls(), "")
        self.with_tools()
        r = self.run_converge("--list-suns", loop=False)
        self.assertIn("moon: luna", r.stdout)
        self.assertNotIn("vega", r.stdout)           # a future release is not offered

    # ---- repository order
    def test_without_the_tool_sunshine_is_appended_last_and_a_misplaced_one_moves(self):
        r = self.run_converge()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(sections(self.conf.read_text()), ["core", "extra", "sunshine"])
        self.conf.write_text(CONF.replace("[core]", "[sunshine]\nSigLevel = PackageRequired DatabaseOptional\nServer = https://old.invalid\n\n[core]"))
        r = self.run_converge()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(sections(self.conf.read_text()), ["core", "extra", "sunshine"])
        self.assertIn("Server = https://example.invalid/r", self.conf.read_text())

    def test_order_with_the_repo_tool_and_optional_repos(self):
        self.with_tools()
        r = self.run_converge("--repos", "cachyos,athena")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(sections(self.conf.read_text()), ["core", "extra", "multilib", "chaotic-aur", "cachyos", "athena", "sunshine"])
        self.assertIn("sunshine-repos enable cachyos", self.calls())
        self.assertIn("sunshine-repos enable athena", self.calls())
        # idempotent: a second run is silent success and enables nothing again
        n = self.calls().count("sunshine-repos enable")
        r = self.run_converge(loop=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.calls().count("sunshine-repos enable"), n)   # not asked for: --repos was not given

    def test_repos_repeated_are_already_enabled_not_changes(self):
        self.with_tools()
        self.run_converge("--repos", "garuda")
        r = self.run_converge("--repos", "garuda", loop=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("already enabled", r.stdout)

    def test_failed_sync_restores_pacman_conf(self):
        (self.fake / "syncfail").write_text("")
        r = self.run_converge(loop=False)
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("pacman.conf restored", r.stdout)
        self.assertEqual(self.conf.read_text(), CONF)

    def test_failed_repo_is_reported(self):
        self.with_tools()
        (self.fake / "reposfail").write_text("")
        r = self.run_converge("--repos", "steamos")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("key check failed", r.stdout)

    # ---- wrappers
    def test_wrapper_packages_are_replaced_and_nothing_else_is_removed(self):
        desktop_wrappers = {
            "cinnamon": "cinnamon nemo gnome-terminal sunshine-base",
            "gnome": "gnome-shell gnome-session nautilus sunshine-base",
            "i3": "i3-wm i3status dmenu sunshine-base",
            "lxqt": "lxqt-session lxqt-panel openbox sunshine-base",
            "mate": "mate-desktop mate-session-manager caja sunshine-base",
            "sway": "sway waybar foot sunshine-base",
            "xfce": "xfce4-session xfce4-panel thunar sunshine-base",
        }
        wrappers = [f"sunshine-app-desktop-{name}" for name in desktop_wrappers]
        (self.fake / "installed").write_text("\n".join([
            "bash", "sunshine-app-firefox", "sunshine-app-zen", *wrappers,
            "firefox", "zen-browser-bin", "sunshine-appliance", "steam",
            *{dep for deps in desktop_wrappers.values() for dep in deps.split()},
        ]) + "\n")
        (self.fake / "deps/sunshine-app-firefox").write_text("firefox>=100  sunshine-base\n")
        (self.fake / "deps/sunshine-app-zen").write_text("zen-browser-bin\n")
        for name, deps in desktop_wrappers.items():
            (self.fake / f"deps/sunshine-app-desktop-{name}").write_text(deps + "\n")
        (self.fake / "files/sunshine-app-zen").write_text("/usr/bin/zen-own\n")        # ships a program of its own: not a wrapper
        r = self.run_converge()
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        inst = self.installed()
        for wrapper in ["sunshine-app-firefox", *wrappers]:
            self.assertNotIn(wrapper, inst)
            self.assertIn(f"pacman -Rdd {wrapper}", self.calls())
        self.assertIn("sunshine-app-zen", inst)
        for keep in ("firefox", "zen-browser-bin", "sunshine-appliance", "steam", "bash"):
            self.assertIn(keep, inst)
        self.assertIn("pacman -Rdd sunshine-app-firefox", self.calls())
        self.assertNotIn("-Rdd sunshine-app-zen", self.calls())
        self.assertIn("-D --asexplicit firefox", self.calls())
        explicit_lines = [line.split("pacman ", 1)[1] for line in self.calls().splitlines()
                          if "pacman -D --asexplicit " in line]
        for deps in desktop_wrappers.values():
            for package in deps.split():
                self.assertIn(package, inst)
                self.assertTrue(any(package in line.split()[2:] for line in explicit_lines), package)

    def test_wrapper_removal_is_idempotent_and_dry_run_changes_nothing(self):
        (self.fake / "installed").write_text("bash\nsunshine-app-firefox\nfirefox\n")
        (self.fake / "deps/sunshine-app-firefox").write_text("firefox\n")
        r = self.run_converge("--dry-run", loop=False)
        self.assertIn("would: replace sunshine-app-firefox", r.stdout)
        self.assertIn("sunshine-app-firefox", self.installed())
        self.assertEqual(self.conf.read_text(), CONF)
        self.assertNotIn("-Rdd", self.calls())
        self.assertEqual(self.run_converge().returncode, 0)
        self.assertEqual(self.run_converge(loop=False).returncode, 0)

    # ---- suns and moons
    def test_sun_and_moons_are_applied_after_the_base_online(self):
        self.with_tools()
        r = self.run_converge("--sun", "betelgeuse", "--moons", "io,luna")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        calls = self.calls().splitlines()
        apply = [i for i, c in enumerate(calls) if c.startswith("sunshine-flavor apply")]
        self.assertEqual(len(apply), 1)
        self.assertEqual(calls[apply[0]], "sunshine-flavor apply betelgeuse --moons io,luna --online")
        self.assertLess(calls.index("pacman -S --needed sunshine-base"), apply[0]) if "pacman -S --needed sunshine-base" in calls else None
        self.assertIn("sunshine-base", self.installed())
        # idempotent
        r = self.run_converge("--sun", "betelgeuse", "--moons", "luna,io", loop=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(len([c for c in self.calls().splitlines() if c.startswith("sunshine-flavor apply")]), 1)

    def test_sun_without_moons_and_dry_run(self):
        self.with_tools()
        r = self.run_converge("--sun", "sol", "--dry-run", loop=False)
        self.assertIn("would: sunshine-flavor apply sol --online", r.stdout)
        self.assertNotIn("sunshine-flavor apply", self.calls())
        r = self.run_converge("--sun", "sol")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("sunshine-flavor apply sol --online", self.calls())

    def test_missing_flavor_tool_installs_sunshine_starmap(self):
        (self.fake / "starmap").write_text("")
        self.env["SUNSHINE_FLAVOR_TOOL"] = str(self.bin / "sunshine-flavor")
        r = self.run_converge("--sun", "sol")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("pacman -S --needed sunshine-starmap", self.calls())
        self.assertIn("sunshine-flavor apply sol --online", self.calls())


if __name__ == "__main__":
    unittest.main()
