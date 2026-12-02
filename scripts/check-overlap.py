#!/usr/bin/env python3
"""Fails when two packages own the same file: pacman refuses to install such a pair ("exists in filesystem").
Packages that declare a conflict with each other (by name or provided name) are never installed together and may share files.
usage: check-overlap.py PACKAGE_FILE..."""
import re
import subprocess
import sys


def read(path):
    def bsdtar(*args):
        return subprocess.run(["bsdtar", *args], capture_output=True, text=True, check=True).stdout
    info = {}
    for line in bsdtar("-xOf", path, ".PKGINFO").splitlines():
        key, sep, value = line.partition(" = ")
        if sep:
            info.setdefault(key, []).append(re.split(r"[<>=:]", value)[0] if key in ("conflict", "provides") else value)
    # directories end in "/"; .PKGINFO, .MTREE and friends are metadata
    files = {f for f in bsdtar("-tf", path).splitlines() if not f.endswith("/") and not f.startswith(".")}
    return {"name": info["pkgname"][0], "conflicts": set(info.get("conflict", [])),
            "names": {info["pkgname"][0], *info.get("provides", [])}, "files": files}


def main(paths):
    owners, shared = {}, {}
    for package in map(read, paths):
        for f in package["files"]:
            for other in owners.get(f, []):
                if not (package["conflicts"] & other["names"] or other["conflicts"] & package["names"]):
                    shared.setdefault((other["name"], package["name"]), []).append(f)
            owners.setdefault(f, []).append(package)
    for (a, b), files in sorted(shared.items()):
        print(f"{a} and {b} both own {len(files)} file(s):", *sorted(files)[:5], sep="\n  ", file=sys.stderr)
    return 1 if shared else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
