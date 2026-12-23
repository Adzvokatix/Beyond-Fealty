#!/usr/bin/env python3
"""The plans of the buildings that stand, to the block, and what John's design document says of them.

    tools/mechanics_plans.py --check FILE   FILE holds what  design_dump --plans  printed: a line for
                                            every plan the build has (its size, its openings, its blocks by
                                            material, the things those are laid from, a hash of every block
                                            in the order it is laid).
        1. The lines must be the kept ones (docs/production/reference_runs/building_plans.txt), the same
           and in the same order: a building's plan is what it was, to the block.
        2. Each plan's row is the one its kind is tied to (tools/mechanics_ties.py), and that row has a
           first tier.
        3. The things its blocks are laid from are among the materials of its row's first tier.
        4. The stock-house and shelter have plans of their specified footprint in metres.
        5. What the carpenter makes in the storehouse (the fittings tied to a thing) is among the
           stock-house's furniture.
      Leaves with 1 at the first fault.
    tools/mechanics_plans.py --record FILE  writes the kept lines anew from FILE (only in a commit
                                            that changes a plan, and says which)

It reads the document and the ties and nothing of the Ada but the dump.  The detailed form of a plan lives in
src/castle-buildings.ads.
"""
import json
import re
import sys

sys.dont_write_bytecode = True
import mechanics_ties  # noqa: E402

KEPT = "docs/production/reference_runs/building_plans.txt"
SIZE = re.compile(r"(\d+(?:\.\d+)?) x (\d+(?:\.\d+)?) m")


def cells(line):
    parts = [p.strip() for p in line.split("|")]
    c = {"name": parts[0].split()[1], "make": parts[0].split()[2]}
    for p in parts[1:]:
        w = p.split()
        c[w[0] if w[0] != "no" else "no_thing"] = w[1:] if w[0] != "no" else w[2:]
    return c


def check(path):
    d = json.load(open(mechanics_ties.DOC))
    lists = mechanics_ties.read()["lists"]
    lines = open(path).read().splitlines()
    got = [x for x in lines if x.startswith("plan ")]
    kept = open(KEPT).read().splitlines()
    if got != kept:
        n = sum(1 for a, b in zip(got, kept) if a != b) + abs(len(got) - len(kept))
        first = next(((a, b) for a, b in zip(got, kept) if a != b), ("", ""))
        print(f"FAIL: the plans as compiled are not the kept ones ({n} lines); the first: '{first[0][:150]}' for '{first[1][:150]}'")
        return 1
    e = lists[("Buildings", "Building_Kind")]
    row_of = {lit.upper(): (e["targets"][lit][0][1] if e["targets"][lit] else None) for lit in e["lits"]}
    rows = {b["id"]: b for b in d["buildings"]}
    tier1 = set(next(t for t in d["construction_tiers"] if t["tier"] == 1)["materials"])
    faults, sizes, loose = [], {}, set()
    for x in got:
        c = cells(x)
        kind, row = c["kind"][0], c["row"][0]
        if row_of.get(kind) != row:
            faults.append(f"{c['name']}: its row is {row} as compiled, {row_of.get(kind)} by the ties")
            continue
        b = rows[row]
        if "1" not in b["tiers"]:
            faults.append(f"{c['name']}: {row} has no first tier in the document")
        allowed = set(b.get("materials", [])) or tier1
        things = set(c["things"]) - {"-"}
        if not things <= allowed:
            faults.append(f"{c['name']}: laid from {' '.join(sorted(things))}; {row}'s first tier is of {' '.join(sorted(allowed))}")
        m = SIZE.search(x)
        if m:
            sizes.setdefault(row, set()).add(frozenset((float(m.group(1)), float(m.group(2)))))
        loose |= set(c["no_thing"]) - {"-"}
    said = []
    for row, footprint in d["mechanics"]["placement_metres"]["buildings"].items():
        width, depth = footprint
        if frozenset(footprint) not in sizes.get(row, set()):
            faults.append(f"no plan of {row} measures {width} x {depth} m")
        else:
            said.append(f"{row} {width} x {depth} m")
    furniture = set(rows["stock_house"].get("furniture", []))
    fit = [x.split("|")[1].split()[1] for x in lines if x.startswith("fitting ")]
    if not fit or not set(fit) <= furniture:
        faults.append(f"the storehouse's fittings are of {' '.join(sorted(set(fit)))}; the stock-house's furniture: {' '.join(sorted(furniture))}")
    if faults:
        print(f"FAIL: the buildings' plans and the document ({len(faults)}):")
        for f in faults[:8]:
            print("  " + f)
        return 1
    kinds = sorted({cells(x)["kind"][0].lower() for x in got})
    print(f"the plans as compiled are the kept ones, to the block: {len(got)} lines the same ({', '.join(kinds)}); each of its "
          f"row's first tier and laid from that tier's things ({' '.join(sorted(tier1))}; no thing of their own: "
          f"{' '.join(sorted(loose)).lower()}); verified footprints ({'; '.join(said)}); the "
          f"storehouse's fittings ({' '.join(sorted(set(fit)))}) are the stock-house's furniture")
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    if len(sys.argv) == 3 and sys.argv[1] == "--record":
        got = [x for x in open(sys.argv[2]).read().splitlines() if x.startswith("plan ")]
        open(KEPT, "w").write("\n".join(got) + "\n")
        print(f"recorded: {KEPT} ({len(got)} lines)")
        sys.exit(0)
    sys.exit("mechanics_plans.py --check FILE | --record FILE")
