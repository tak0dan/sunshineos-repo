#!/usr/bin/env python3
"""Which packages the transition must add to the old release, from two extracted repository databases.
usage: transition-plan.py OLD_DB OLD_FILES NEW_DB NEW_FILES ROOT...
Prints "add FILENAME" per package and "external NAME" per dependency neither repository has. Exits 1 on a problem."""
import re
import subprocess
import sys
import tarfile


def entries(path):
    """{package name: {FIELD: [values]}} from a pacman .db or .files archive."""
    found = {}
    with tarfile.open(path) as tar:
        for member in tar:
            if not member.isfile() or member.name.split("/")[-1] not in ("desc", "depends", "files"):
                continue
            entry = found.setdefault(member.name.split("/")[0], {})
            field = None
            for line in tar.extractfile(member).read().decode().split("\n"):
                if re.fullmatch(r"%[A-Z0-9]+%", line):
                    field = line.strip("%")
                    entry.setdefault(field, [])
                elif line and field:
                    entry[field].append(line)
    return {e["NAME"][0] if "NAME" in e else key.rsplit("-", 2)[0]: e for key, e in found.items()}


def bare(dep):
    return re.split(r"[<>=]", dep, maxsplit=1)[0]


def providers(db):
    table = {name: name for name in db}
    for name, e in db.items():
        for item in e.get("PROVIDES", []):
            table.setdefault(bare(item), name)
    return table


def newer(a, b):
    return subprocess.run(["vercmp", a, b], capture_output=True, text=True, check=True).stdout.strip() == "1"


def main(old_db, old_files, new_db, new_files, *roots):
    old, new = entries(old_db), entries(new_db)
    old_provides, new_provides = providers(old), providers(new)
    add, external, queue, problems = {}, set(), list(roots), []
    for root in roots:
        if root not in new:
            problems.append(f"{root} is not in the new repository")
        elif root in old and not newer(new[root]["VERSION"][0], old[root]["VERSION"][0]):
            problems.append(f"{root} {new[root]['VERSION'][0]} is not newer than the old release "
                            f"({old[root]['VERSION'][0]}): installed systems would not upgrade; raise pkgrel")
    while queue:
        wanted = queue.pop(0)
        name = new_provides.get(wanted)
        if name is None:
            if wanted not in old_provides:
                external.add(wanted)
            continue
        if name in add or (name in old and not newer(new[name]["VERSION"][0], old[name]["VERSION"][0])):
            continue
        add[name] = new[name]
        queue += [bare(d) for d in new[name].get("DEPENDS", [])]

    # a file that another package of the old release owns would stop the update on systems that have it
    def file_lists(path, names):
        listing = entries(path)
        return {n: {f for f in listing.get(n, {}).get("FILES", []) if not f.endswith("/")} for n in names}

    mine = file_lists(new_files, add)
    theirs = file_lists(old_files, [n for n in old if n not in add])
    for name, files in sorted(mine.items()):
        for other, others in sorted(theirs.items()):
            both = files & others
            if both:
                problems.append(f"{name} and the old release's {other} both ship: {' '.join(sorted(both)[:5])}")

    # installed systems keep the rescue image across the upgrade (sunshine-base.install): its tool and service must come along
    shipped, was = set().union(*mine.values()), file_lists(old_files, ["sunshine-base"])["sunshine-base"]
    for path in ("usr/bin/sunshine-rescue-boot", "usr/lib/systemd/system/sunshine-rescue-boot.service"):
        if path in was and path not in shipped:
            problems.append(f"the old sunshine-base ships {path} and no added package does")

    for problem in problems:
        print(f"problem: {problem}", file=sys.stderr)
    for name in sorted(add):
        print(f"add {add[name]['FILENAME'][0]}")
    for name in sorted(external):
        print(f"external {name}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
