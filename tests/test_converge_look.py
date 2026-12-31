#!/usr/bin/env python3
"""The marks and colours of sunshine-converge: its own output functions, cut out of the script and run in a pipe and on a terminal."""
import re
import shlex
import subprocess
import unittest
from pathlib import Path

SCRIPT = (Path(__file__).resolve().parent.parent / "overlay/usr/bin/sunshine-converge").read_text()
BLOCK = SCRIPT[SCRIPT.index("\nY=$'"):SCRIPT.index("\n", SCRIPT.index("\nlog() {") + 1)]
CALLS = "changed=0; problems=0; DRY=1\n" + BLOCK + "\nlog Title; ok fine; did done; need broken; act step; echo problems=$problems\n"


def run(env, tty):
    base = {"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8", "TERM": "xterm-256color", **env}
    cmd = ["bash", "-c", CALLS]
    if tty:     # util-linux script(1) gives a real terminal
        cmd = ["script", "-qec", "bash -c " + shlex.quote(CALLS), "/dev/null"]
    return subprocess.run(cmd, capture_output=True, text=True, env=base, stdin=subprocess.DEVNULL, timeout=60).stdout.replace("\r", "")


class Look(unittest.TestCase):
    def test_colour_only_on_a_terminal_without_no_color(self):
        self.assertIn("\x1b[32m", run({}, True))
        for out in (run({}, False), run({"NO_COLOR": "1"}, True), run({"TERM": "dumb"}, True)):
            self.assertNotIn("\x1b", out)

    def test_symbols_stay_with_no_color(self):
        out = run({"NO_COLOR": "1"}, True)
        for text in ("\u2600 Title", "\u2714 fine", "\u21ba done", "\u2718 broken", "would: step", "problems=1"):
            self.assertIn(text, out)

    def test_ascii_on_the_console_and_without_utf8(self):
        for env in ({"TERM": "linux"}, {"TERM": "dumb"}, {"LANG": "C"}, {"SUNSHINE_ASCII": "1"}):
            out = re.sub(r"\x1b\[[0-9;]*m", "", run(env, False))
            self.assertTrue(out.isascii(), (env, out))
            for text in ("* Title", "+ fine", "~ done", "x broken", "... would: step"):
                self.assertIn(text, out, env)


if __name__ == "__main__":
    unittest.main()
