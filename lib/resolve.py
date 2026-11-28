#!/usr/bin/env python3
"""Read packages.yaml and print what to install for one distro family.

Usage:
  resolve.py CONFIG --list-groups                 # "name<TAB>description" per group
  resolve.py CONFIG --check                        # validate the whole file
  resolve.py CONFIG FAMILY GROUP packages|flatpaks|hooks
"""
import sys

import yaml

FAMILIES = ("fedora", "rhel", "debian", "arch", "suse")
# A family that isn't listed in an entry falls back to its parent before the generic name.
FALLBACK = {"rhel": "fedora"}
GROUP_KEYS = {"description", "packages", "flatpaks", "hooks"}


def fail(msg):
    print(f"packages.yaml: {msg}", file=sys.stderr)
    sys.exit(2)


def as_list(value, where):
    if value is None:
        return []
    if isinstance(value, str):
        return [value]
    if isinstance(value, list) and all(isinstance(v, str) for v in value):
        return value
    fail(f"{where}: expected a name or a list of names, got {value!r}")


def resolve_entry(entry, family, where):
    """Turn one item in a 'packages' list into the real package names for a family."""
    if isinstance(entry, str):
        return [entry]
    if not isinstance(entry, dict) or "name" not in entry:
        fail(f"{where}: each package must be a name or a mapping with 'name'")
    unknown = set(entry) - {"name", *FAMILIES}
    if unknown:
        fail(f"{where} ({entry['name']}): unknown keys {sorted(unknown)}")
    for fam in (family, FALLBACK.get(family)):
        if fam in entry:
            return as_list(entry[fam], f"{where} ({entry['name']}.{fam})")
    return [entry["name"]]


def load(path):
    try:
        with open(path) as f:
            data = yaml.safe_load(f)
    except (OSError, yaml.YAMLError) as e:
        fail(str(e))
    groups = (data or {}).get("groups")
    if not isinstance(groups, dict) or not groups:
        fail("needs a top-level 'groups:' mapping")
    for name, group in groups.items():
        if not isinstance(group, dict):
            fail(f"group '{name}' must be a mapping")
        unknown = set(group) - GROUP_KEYS
        if unknown:
            fail(f"group '{name}': unknown keys {sorted(unknown)}")
    return groups


def packages_for(group, family, gname):
    out = []
    for i, entry in enumerate(group.get("packages") or []):
        for pkg in resolve_entry(entry, family, f"{gname}.packages[{i}]"):
            if pkg not in out:
                out.append(pkg)
    return out


def main(argv):
    if len(argv) < 2:
        fail(__doc__)
    groups = load(argv[1])

    if argv[2:] == ["--list-groups"]:
        for name, g in groups.items():
            print(f"{name}\t{g.get('description', name)}")
        return
    if argv[2:] == ["--check"]:
        for name, g in groups.items():
            for fam in FAMILIES:
                packages_for(g, fam, name)
            as_list(g.get("flatpaks"), f"{name}.flatpaks")
            as_list(g.get("hooks"), f"{name}.hooks")
        print("ok")
        return
    if len(argv) != 5:
        fail(__doc__)

    family, gname, what = argv[2:]
    if family not in FAMILIES:
        fail(f"unknown family '{family}'")
    if gname not in groups:
        fail(f"no group named '{gname}'")
    group = groups[gname]
    if what == "packages":
        items = packages_for(group, family, gname)
    elif what in ("flatpaks", "hooks"):
        items = as_list(group.get(what), f"{gname}.{what}")
    else:
        fail(f"unknown field '{what}'")
    print("\n".join(items))


if __name__ == "__main__":
    main(sys.argv)
