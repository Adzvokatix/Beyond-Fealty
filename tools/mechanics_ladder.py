#!/usr/bin/env python3
"""The ladder read from John's design document: who may take up each trade that stands, the skill it
is taken up by and the building it waits for, set beside the table the build compiled
(src/castle-job_ladder.ads, printed by  design_dump --ladder).

    tools/mechanics_ladder.py --check FILE   FILE holds what  design_dump --ladder  printed.  Every cell
                                             the build marks "row" must be what the document's row
                                             gives through the ties; every cell it marks "built" (the
                                             build's own, where the build is not the row) must indeed
                                             not be the row's: an exception the document has caught up
                                             with is a fault too.  Leaves with 1 at the first of either.
    tools/mechanics_ladder.py                the document's side alone, a line a job and a trade

It reads the document and the ties (tools/mechanics_ties.py, from src/castle-rows.ads) and nothing of
src/castle-job_ladder.ads: the two readings are made apart.  The rule, as there: a trade may be taken up
by one whose job the trade's row rises from; where the row names a trade, that trade's row is
followed down to a job the build gives (Claude's reading, not John's ruling).
"""
import json
import sys

sys.dont_write_bytecode = True
import mechanics_ties  # noqa: E402


def document():
    d = json.load(open(mechanics_ties.DOC))
    jobs = {j["id"]: j for j in d["jobs"]}
    ties = mechanics_ties.read()
    lists = ties["lists"]

    def one(pkg, typ):
        """literal -> the id of its row (None: no row), in the list's order"""
        e = lists[(pkg, typ)]
        return [(lit, (e["targets"][lit][0][1] if e["targets"][lit] else None)) for lit in e["lits"]]

    given = one("Colony", "Job_Kind")
    trades = one("Colony", "Trade_Kind")
    skills = {row: lit for lit, row in one("Colony", "Skill_Kind")}
    buildings = {row: lit for lit, row in one("Buildings", "Building_Kind")}
    # The lake workplace has its own design row on a shared hovel frame.
    if "fisher_hut" in ties["built_otherwise"]["buildings"]:
        buildings["fisher_hut"] = buildings["serf_dwelling"] + "@FISHER_HUT"
    given_rows = {row for _, row in given if row}

    def under(r, depth=8):
        """the rows a row rises from, followed down through rows that are not given jobs"""
        out = set()
        for p in jobs[r].get("from", []):
            out.add(p)
            if p not in given_rows and depth > 0:
                out |= under(p, depth - 1)
        return out

    lines = []
    for lit, row in given:
        if row:
            lines.append({"kind": "job", "lit": lit.upper(), "row": row,
                          "skill": skills.get(jobs[row]["trains"], "?").upper()})
    for lit, row in trades:
        if row:
            up = under(row)
            frm = [g.upper() for g, grow in given if grow in up]
            direct = any(grow in jobs[row].get("from", []) for _, grow in given if grow)
            at = jobs[row].get("works_at", {}).get("building")
            lines.append({"kind": "trade", "lit": lit.upper(), "row": row,
                          "from": " ".join(frm) or "-", "direct": direct,
                          "named": frm[0] if frm else "-",
                          "skill": skills.get(jobs[row]["trains"], "?").upper(),
                          "stands": ("-" if at is None else buildings[at].upper() if at in buildings else None),
                          "at": at, "zone": jobs[row].get("works_at", {}).get("zone")})
    return lines


def say(x):
    if x["kind"] == "job":
        return f"job {x['lit']} | row {x['row']} | skill {x['skill']}"
    stands = x["stands"] if x["stands"] is not None else f"(a building the build has none of: {x['at']})"
    return (f"trade {x['lit']} | row {x['row']} | from {x['from']}{'' if x['direct'] else ' (followed down)'}"
            f" | named {x['named']} | skill {x['skill']} | stands {stands}"
            + (f" (the row's zone: {x['zone']})" if x["zone"] else ""))


def check(path):
    doc = {(x["kind"], x["lit"]): x for x in document()}
    seen, cells, own, faults = set(), 0, [], []
    for line in open(path).read().splitlines():
        parts = [p.strip() for p in line.split("|")]
        kind, lit = parts[0].split()
        d = doc.get((kind, lit))
        if d is None:
            faults.append(f"{kind} {lit}: the build has a line the document and the ties give none for")
            continue
        seen.add((kind, lit))
        got = {}
        for p in parts[1:]:
            w = p.split()
            got[w[0]] = w[1:]
        if got["row"] != [d["row"]]:
            faults.append(f"{kind} {lit}: its row is {' '.join(got['row'])} as compiled, {d['row']} by the ties")
        for cell in (("skill",) if kind == "job" else ("from", "skill", "stands")):
            words = got[cell]
            mark = "row"
            value = words
            if words[-1] == "built":
                mark, value = "built", words[:-1]
            elif words[-2:] == ["row", "followed"]:
                value = words[:-2]
            elif words[-1] == "row":
                value = words[:-1]
            else:
                faults.append(f"{kind} {lit}: {cell} is not marked the row's or the build's")
                continue
            want = d[cell].split() if d[cell] is not None else None
            cells += 1
            if mark == "row":
                if value != want:
                    faults.append(f"{kind} {lit}: {cell} is {' '.join(value)} as compiled and marked the row's; "
                                  f"the document gives {'nothing the build has' if want is None else ' '.join(want)}")
                if cell == "from" and (words[-2:] == ["row", "followed"]) == d["direct"]:
                    faults.append(f"{kind} {lit}: whether its row names a given job itself is not as compiled")
            else:
                if value == want:
                    faults.append(f"{kind} {lit}: {cell} is marked the build's own, and the document's row now gives "
                                  f"the same ({' '.join(value)}): the exception is to go")
                else:
                    own.append(f"{lit.lower()}: {cell} {' '.join(value)}, the row: "
                               + (d["at"] or "none"))
        if kind == "trade" and got["named"] != [d["named"]]:
            faults.append(f"{kind} {lit}: named to it one is given {' '.join(got['named'])}; the document's first is {d['named']}")
    for key in doc:
        if key not in seen:
            faults.append(f"{key[0]} {key[1]}: tied to a row, and the build's ladder has no line for it")
    if faults:
        print(f"FAIL: the ladder as compiled is not the document's ({len(faults)}):")
        for f in faults[:8]:
            print("  " + f)
        return 1
    print(f"the ladder as compiled is the document's: {len(seen)} lines, {cells} cells the colony reads, "
          f"{cells - len(own)} of them the row's, {len(own)} the build's own ({'; '.join(own)})")
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    if len(sys.argv) != 1:
        sys.exit("mechanics_ladder.py [--check FILE]")
    for x in document():
        print(say(x))
