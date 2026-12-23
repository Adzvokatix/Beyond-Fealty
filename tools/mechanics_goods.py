#!/usr/bin/env python3
"""The goods read from John's design document: where the stockyard keeps each thing and what it is
shown as with no model of its own, set beside the table the build compiled (src/castle-goods.ads,
printed by  design_dump --goods).

    tools/mechanics_goods.py --check FILE   FILE holds what  design_dump --goods  printed.  Its "thing"
                                            lines (one for every thing of the document) must be the
                                            lines this prints from the document, the same and in the
                                            same order.  Of its "kind" lines (one for every kind the
                                            colony has): where a kind is kept and marked "row" must be
                                            its row's place; marked "built" (the build's own, where the
                                            build is not the row) it must indeed not be the row's; a kind
                                            with no row is kept nowhere.  Leaves with 1 at the first fault.
    tools/mechanics_goods.py                the document's side alone

It reads the document and the ties (tools/mechanics_ties.py) and nothing of src/castle-goods.ads.  The
two rules are written out again here, apart: a row's "stored_in" gives the place (open_yard: the yard;
stock_house: the house; none: nowhere; anything else: elsewhere), and its category the stand-in (the
mapping is Claude's, not John's: a drink a barrel; food, seed, raw and consumable a sack; tool, weapon,
armor, clothing, improved, advanced, trade and decoration a crate; the rest none).
"""
import json
import sys

sys.dont_write_bytecode = True
import mechanics_ties  # noqa: E402

PLACE = {"open_yard": "yard", "stock_house": "house", "none": "nowhere"}
STAND_IN = {"drink": "barrel", "food": "sack", "seed": "sack", "raw": "sack", "consumable": "sack",
            "tool": "crate", "weapon": "crate", "armor": "crate", "clothing": "crate", "improved": "crate",
            "advanced": "crate", "trade": "crate", "decoration": "crate",
            "furniture": "no_stand_in", "fixture": "no_stand_in", "vehicle": "no_stand_in",
            "livestock": "no_stand_in"}


def document():
    d = json.load(open(mechanics_ties.DOC))
    things = []
    for r in d["resources"]:
        if r["category"] not in STAND_IN:
            sys.exit(f"mechanics_goods.py: {r['id']}: a category this has no stand-in for: {r['category']}")
        things.append((r["id"], PLACE.get(r["stored_in"], "elsewhere"), STAND_IN[r["category"]], r["stored_in"]))
    e = mechanics_ties.read()["lists"][("Colony", "Item_Kind")]
    kinds = [(lit.upper(), (e["targets"][lit][0][1] if e["targets"][lit] else None)) for lit in e["lits"]]
    return things, kinds


def check(path):
    things, kinds = document()
    place = {t[0]: t[1] for t in things}
    stored = {t[0]: t[3] for t in things}
    lines = open(path).read().splitlines()
    got_things = [x for x in lines if x.startswith("thing ")]
    want_things = [f"thing {i} | place {p} | stand-in {s}" for i, p, s, _ in things]
    if got_things != want_things:
        n = sum(1 for a, b in zip(got_things, want_things) if a != b) + abs(len(got_things) - len(want_things))
        first = next(((a, b) for a, b in zip(got_things, want_things) if a != b), ("", ""))
        print(f"FAIL: the things as compiled and the document differ ({n} lines); the first: '{first[0]}' for '{first[1]}'")
        return 1
    faults, own, by_row, no_row = [], [], 0, 0
    got_kinds = {}
    for x in lines:
        if x.startswith("kind "):
            parts = [p.strip() for p in x.split("|")]
            got_kinds[parts[0].split()[1]] = (parts[1].split()[1], parts[2].split()[1:])
    for lit, row in kinds:
        if lit not in got_kinds:
            faults.append(f"{lit}: a kind of the colony's with no line as compiled")
            continue
        grow, kept = got_kinds[lit]
        if grow != (row or "-"):
            faults.append(f"{lit}: its row is {grow} as compiled, {row or '-'} by the ties")
            continue
        if row is None:
            no_row += 1
            if kept != ["nowhere"]:
                faults.append(f"{lit}: it has no row and is kept {' '.join(kept)} as compiled")
        elif kept[-1] == "row":
            by_row += 1
            if kept[0] != place[row]:
                faults.append(f"{lit}: kept {kept[0]} as compiled and marked its row's; the document: {place[row]} ({stored[row]})")
        elif kept[-1] == "built":
            if kept[0] == place[row]:
                faults.append(f"{lit}: kept {kept[0]} is marked the build's own, and the document's row now gives the same: "
                              "the exception is to go")
            else:
                own.append(f"{lit.lower()}: {kept[0]}, the row: {stored[row]}")
        else:
            faults.append(f"{lit}: where it is kept is not marked its row's or the build's")
    for lit in got_kinds:
        if lit not in {k for k, _ in kinds}:
            faults.append(f"{lit}: a line as compiled for a kind the colony's list does not have")
    if faults:
        print(f"FAIL: where the colony's kinds are kept is not the document's ({len(faults)}):")
        for f in faults[:8]:
            print("  " + f)
        return 1
    n = {p: sum(1 for t in things if t[1] == p) for p in ("yard", "house", "nowhere", "elsewhere")}
    s = {p: sum(1 for t in things if t[2] == p) for p in ("sack", "barrel", "crate", "no_stand_in")}
    print(f"the goods as compiled are the document's: {len(things)} things the same (kept in the yard {n['yard']}, "
          f"the house {n['house']}, nowhere {n['nowhere']}, elsewhere {n['elsewhere']}; shown as a sack {s['sack']}, "
          f"a barrel {s['barrel']}, a crate {s['crate']}, nothing {s['no_stand_in']}); of the colony's {len(kinds)} kinds "
          f"{by_row} kept where their row says, {len(own)} by the build's own word ({'; '.join(own)}), {no_row} with no row")
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    if len(sys.argv) != 1:
        sys.exit("mechanics_goods.py [--check FILE]")
    things, kinds = document()
    for i, p, s, _ in things:
        print(f"thing {i} | place {p} | stand-in {s}")
    for lit, row in kinds:
        print(f"kind {lit} | row {row or '-'}" + (f" | the row's place: {dict((t[0], t[1]) for t in things)[row]}" if row else ""))
