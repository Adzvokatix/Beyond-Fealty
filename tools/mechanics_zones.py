#!/usr/bin/env python3
"""Compare the compiled zones, node purposes, lots and building hosts to the design.

    tools/mechanics_zones.py --check FILE [--doc COPY]

FILE is the output of design_dump --zones. A lot keeps its own dimensions
even when its building belongs to the stockyard. An undesignated stockpile
has no node row.
"""
import json
import math
import sys

sys.dont_write_bytecode = True
import mechanics_ties  # noqa: E402

ROLES = ["hub", "area", "node"]


def node_error(zone):
    """Use the same rules before generating Ada and in the quick data check."""
    if zone.get("kind") not in ROLES:
        return "expected a hub, area or node"
    if zone["kind"] != "node":
        return "only a work node has a node definition" if "node" in zone else None
    node = zone.get("node")
    if not isinstance(node, dict) or not isinstance(node.get("name"), str) or not node["name"].strip():
        return "a work node needs a name"
    unknown = node.keys() - {"name", "stores", "work", "grows", "placed_on", "expansion"}
    if unknown:
        return f"unknown node fields {sorted(unknown)}"
    for key in ("stores", "work", "grows"):
        values = node.get(key)
        if not isinstance(values, list) or not all(isinstance(v, str) for v in values):
            return f"node.{key} must be a list of ids"
        if len(values) != len(set(values)):
            return f"duplicate id in node.{key}"
    if not set(node["grows"]) <= set(zone["buildings"]):
        return "a node may grow only buildings allowed in its zone"
    return None


def placement_error(sizes):
    def length(n):
        return type(n) in (int, float) and math.isfinite(n) and n > 0

    if not isinstance(sizes, dict) or not all(length(sizes.get(k)) for k in ("square_side", "square_with_path")):
        return "missing or invalid square dimensions"
    if sizes["square_with_path"] <= sizes["square_side"]:
        return "the square needs room for its perimeter path"
    for group, required in (("boxes", {"stockpile", "stockyard", "stable"}), ("buildings", {"stock_house", "stable"})):
        rows = sizes.get(group)
        if not isinstance(rows, dict) or not required <= rows.keys():
            return f"missing {group} dimensions"
        for key, pair in rows.items():
            if not isinstance(pair, list) or len(pair) != 2 or not all(map(length, pair)):
                return f"{group}.{key} needs two positive lengths in metres"
    return None


def check(path, doc=None):
    d = json.load(open(doc or mechanics_ties.DOC))
    lists = mechanics_ties.read(doc=doc or mechanics_ties.DOC)["lists"]
    zones = {z["id"]: z for z in d["zones"]}
    blds = {b["id"]: b for b in d["buildings"]}
    lines = open(path).read().splitlines()
    sizes = d["mechanics"].get("placement_metres")
    if error := placement_error(sizes):
        print(f"FAIL: mechanics.placement_metres: {error}")
        return 1
    faults, tied = [], set()

    def cells(x):
        return {p.split()[0]: p.split()[1:] for p in [q.strip() for q in x.split("|")][1:]}

    def ties(typ):
        e = lists[("Colony", typ)]
        return {lit.upper(): (e["targets"][lit][0][1] if e["targets"][lit] else None) for lit in e["lits"]}

    for word, typ in (("zone", "Zone_Kind"), ("box", "Box_Kind"), ("purpose", "Pile_Purpose")):
        want = ties(typ)
        got = {x.split()[1]: cells(x) for x in lines if x.startswith(word + " ")}
        if set(got) != set(want):
            faults.append(f"the build's {typ} as compiled and as the ties have it differ: {sorted(set(got) ^ set(want))}")
        for lit, c in got.items():
            row = c["row"][0]
            if row != (want.get(lit) or "-"):
                faults.append(f"{lit}: its row is {row} as compiled, {want.get(lit)} by the ties")
                continue
            if word == "box":
                key = lit.lower().removesuffix("_box")
                footprint = [float(c["along"][0]), float(c["back"][0])]
                if footprint != sizes["boxes"].get(key):
                    faults.append(f"{lit}: {footprint} m differs from the specified lot")
            if lit in ("STOCKPILE_ZONE", "STOCKPILE_BOX", "NO_PURPOSE"):
                if row != "-":
                    faults.append(f"{lit}: an ordinary pile must not imply a purpose")
                continue
            if row not in zones:
                faults.append(f"{lit}: missing a design row")
                continue
            tied.add(row)
            if zones[row]["designated_by"] != "player":
                faults.append(f"{lit}: {row} must be designated by the player")
            if word == "purpose" and zones[row]["kind"] != "node":
                faults.append(f"{lit}: {row} is not a work node")
            if lit in ("STABLE_ZONE", "STABLE_BOX") and row != blds["stable"]["zone"]:
                faults.append(f"{lit}: {row} differs from the stable's primary zone")
    sq = next((cells(x) for x in lines if x.startswith("square ")), None)
    if (not sq or sq["row"] != ["village_stake"] or float(sq["side"][0]) != sizes["square_side"]
            or float(sq["with"][2]) != sizes["square_with_path"]):
        faults.append("the home square or its perimeter path differs from the specified dimensions")
    want = {lit.upper(): (e[0][1] if e else None)
            for lit, e in lists[("Buildings", "Building_Kind")]["targets"].items()}
    seen = set()
    for x in lines:
        if x.startswith("building "):
            lit, c = x.split()[1], cells(x)
            row, zone = c["row"][0], c["zone"][0]
            seen.add(lit)
            if want.get(lit) != row or blds.get(row, {}).get("zone") != zone:
                faults.append(f"{lit}: row {row} in zone {zone} as compiled; the ties and the document: {want.get(lit)}, {blds.get(row, {}).get('zone')}")
            elif zone not in tied:
                faults.append(f"{lit}: its row is in the zone {zone}, which nothing of the build is tied to")
            elif row not in zones[zone]["buildings"]:
                faults.append(f"{lit}: the zone {zone} does not list {row} among its buildings")
    if seen != set(want):
        faults.append(f"building hosts differ from the ties: {sorted(seen ^ set(want))}")
    if faults:
        print(f"FAIL: the zones that stand and the document ({len(faults)}):")
        for f in faults[:8]:
            print("  " + f)
        return 1
    print(f"verified {len(tied)} of {len(zones)} zone rows ({', '.join(sorted(tied))}), the square and path, "
          f"{len(sizes['boxes'])} lot sizes and {len(seen)} building hosts")
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    if len(sys.argv) == 5 and sys.argv[1] == "--check" and sys.argv[3] == "--doc":
        sys.exit(check(sys.argv[2], sys.argv[4]))
    sys.exit("mechanics_zones.py --check FILE [--doc COPY]")
