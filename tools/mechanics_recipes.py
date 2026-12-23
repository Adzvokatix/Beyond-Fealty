#!/usr/bin/env python3
"""The recipes read from John's design document: who makes each and of what, in the build's terms, set
beside the table the build compiled (src/castle-recipes.ads, printed by  design_dump --recipes).

    tools/mechanics_recipes.py --check FILE   FILE holds what  design_dump --recipes  printed.  Its
                                              "recipe" lines (one for every recipe of the document)
                                              must be the lines this prints from the document, the same
                                              and in the same order.  Of its "fitting" lines (one for
                                              every fitting the colony has): a fitting tied to a thing
                                              is made, by a recipe that gives that thing, whose job is
                                              the trade named and whose one input is the kind named; how
                                              many of it, marked "row", must be the row's; marked "built"
                                              (the build's own) it must indeed not be the row's.  Leaves
                                              with 1 at the first fault.
    tools/mechanics_recipes.py                the document's side alone

It reads the document and the ties (tools/mechanics_ties.py) and nothing of src/castle-recipes.ads.  The
rules are written out again here, apart: a recipe whose job is "self" is made by whoever needs it; else
by the trade tied to its job's row, else by the job the player gives tied to it, else by nobody; a slot
of its inputs ("a|b": either) is the first kind of the colony's own list tied to one of the things it
takes, or none.
"""
import json
import sys

sys.dont_write_bytecode = True
import mechanics_ties  # noqa: E402


def tied(lists, typ):
    e = lists[("Colony", typ)]
    return [(lit.upper(), (e["targets"][lit][0][1] if e["targets"][lit] else None)) for lit in e["lits"]]


def document():
    d = json.load(open(mechanics_ties.DOC))
    lists = mechanics_ties.read()["lists"]
    kinds, trades, jobs = tied(lists, "Item_Kind"), tied(lists, "Trade_Kind"), tied(lists, "Job_Kind")
    fittings = tied(lists, "Fitting")

    def maker(job):
        if job == "self":
            return "need"
        for lit, row in trades:
            if row == job:
                return "trade " + lit
        for lit, row in jobs:
            if row == job:
                return "job " + lit
        return "nobody"

    def kind(slot):
        takes = set(slot.split("|"))
        return next((lit for lit, row in kinds if row in takes), "-")

    recipes = []
    for r in d["recipes"]:
        ins = [kind(k) for k, n in r.get("inputs", {}).items() if n > 0]
        recipes.append(dict(id=r["id"], by=maker(r["job"]), ins=ins, row=r))
    return recipes, fittings


def line(r):
    result = f"recipe {r['id']} | by {r['by']} | in {' '.join(r['ins']) if r['ins'] else 'none'}"
    if r["id"] == "fish_lake":
        result += f" | fish {r['row']['outputs'].get('fish', '-')}"
    return result


def check(path):
    recipes, fittings = document()
    by_id = {r["id"]: r for r in recipes}
    lines = open(path).read().splitlines()
    got = [x for x in lines if x.startswith("recipe ")]
    want = [line(r) for r in recipes]
    if got != want:
        n = sum(1 for a, b in zip(got, want) if a != b) + abs(len(got) - len(want))
        first = next(((a, b) for a, b in zip(got, want) if a != b), ("", ""))
        print(f"FAIL: the recipes as compiled and the document differ ({n} lines); the first: '{first[0]}' for '{first[1]}'")
        return 1
    faults, made, own, by_row = [], [], [], 0
    got_fit = {}
    for x in lines:
        if x.startswith("fitting "):
            parts = [p.strip() for p in x.split("|")]
            got_fit[parts[0].split()[1]] = parts[1:]
    for lit, thing in fittings:
        if lit not in got_fit:
            faults.append(f"{lit}: a fitting of the colony's with no line as compiled")
            continue
        cells = got_fit[lit]
        if thing is None:
            if cells != ["not made"]:
                faults.append(f"{lit}: it is tied to no thing and is made as compiled")
            continue
        if cells == ["not made"]:
            faults.append(f"{lit}: it is tied to {thing} and nothing makes it as compiled")
            continue
        c = {p.split()[0]: p.split()[1:] for p in cells}
        r = by_id.get(c["recipe"][0])
        if r is None:
            faults.append(f"{lit}: made by {c['recipe'][0]}, which the document has no recipe of")
            continue
        outs = {a for k in r["row"].get("outputs", {}) for a in k.split("|")}
        if thing not in outs:
            faults.append(f"{lit}: {r['id']} gives {' '.join(sorted(outs))}, not its thing ({thing})")
        if r["by"] != "trade " + c["by"][0]:
            faults.append(f"{lit}: made by {c['by'][0]} as compiled; {r['id']}'s job ({r['row']['job']}) is: {r['by']}")
        if len(r["ins"]) != 1 or [c["in"][0]] != r["ins"] or c["in"][-1] != "row":
            faults.append(f"{lit}: of {' '.join(c['in'])} as compiled; {r['id']} takes: {' '.join(r['ins']) or 'none'}")
            continue
        n_row = next(iter(r["row"]["inputs"].values()))
        if c["amount"][-1] == "row":
            by_row += 1
            if int(c["amount"][0]) != n_row:
                faults.append(f"{lit}: {c['amount'][0]} of it as compiled and marked the row's; the document: {n_row}")
        elif c["amount"][-1] == "built":
            if int(c["amount"][0]) == n_row:
                faults.append(f"{lit}: {c['amount'][0]} of it is marked the build's own, and the document's row now gives the "
                              "same: the exception is to go")
            else:
                own.append(f"{lit.lower()}: {c['amount'][0]}, the row: {n_row}")
        else:
            faults.append(f"{lit}: how many is not marked the row's or the build's")
        made.append((lit, r, c))
    for lit in got_fit:
        if lit not in {k for k, _ in fittings}:
            faults.append(f"{lit}: a line as compiled for a fitting the colony's list does not have")
    if faults:
        print(f"FAIL: the fittings the carpenter makes are not the document's ({len(faults)}):")
        for f in faults[:8]:
            print("  " + f)
        return 1
    by = {w: sum(1 for r in recipes if r["by"].split()[0] == w) for w in ("need", "trade", "job", "nobody")}
    whole = sum(1 for r in recipes if r["ins"] and "-" not in r["ins"])
    none = sum(1 for r in recipes if not r["ins"])
    used = sorted({r["id"] for _, r, _ in made})
    places = sorted({r["row"].get("at", "-") for _, r, _ in made})
    secs = "; ".join(f"{lit.lower()}: {c['seconds'][0]} s" for lit, _, c in made)
    print(f"the recipes as compiled are the document's: {len(recipes)} recipes the same (made by whoever needs it "
          f"{by['need']}, by a trade of the build's {by['trade']}, by a job it gives {by['job']}, by a job it has none of "
          f"{by['nobody']}; every input a kind the stores hold {whole}, no input {none}); of the colony's "
          f"{len(fittings)} fittings {len(made)} made, by {len(used)} recipes ({', '.join(used)}): the maker and the kind "
          f"brought the row's ({2 * len(made)} cells), how many of it the row's {by_row}, the build's own {len(own)} "
          f"({'; '.join(own)}); made where they stand (the row: {', '.join(places)}); the work's time the build's, the "
          f"document has none ({secs})")
    return 0


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--check":
        sys.exit(check(sys.argv[2]))
    if len(sys.argv) != 1:
        sys.exit("mechanics_recipes.py [--check FILE]")
    recipes, fittings = document()
    for r in recipes:
        print(line(r))
    for lit, thing in fittings:
        print(f"fitting {lit} | thing {thing or '-'}")
