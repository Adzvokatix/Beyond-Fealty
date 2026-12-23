#!/usr/bin/env python3
"""What each part of the design document needs before it can be built, and in what order that puts them.

    tools/mechanics_order.py            the summary: each branch of jobs, wave by wave
    tools/mechanics_order.py -v         every job, building and recipe with what it waits for
    tools/mechanics_order.py --tsv      one line a job, tab separated (for a table)

It reads docs/design/castle_game_data.json (John's; nothing is written to it) and
src/castle-rows.ads (which ids the build has a thing for: read by tools/mechanics_ties.py),
and changes nothing.

A WAVE is how many steps of the document's own chains a thing is from what stands today:

    wave 0   the build has a thing for it, or it comes on the two carts at the start (game_start)
    wave 1   everything it needs is of wave 0
    wave n   everything it needs is of a wave under n

What a thing needs, read from the document's own fields and from nothing else:

    a job       one of the jobs it rises from (`from`), the skill it requires, the building or zone
                it works at, its kit, its research
    a building  its zone, and the lowest construction tier it has (that tier's materials and the jobs
                that build it); not its furniture, which a recipe names itself where it needs it
    a recipe    its job, the building it is made at, its inputs (in `a|b` either will do), the tools it
                requires, its source in the world, its research
    a resource  any one recipe that makes it

Three things the document names and has no section for are counted as SYSTEMS, and a thing that needs
one is listed under it instead of in a wave, since no chain of the document's reaches it:

    research     a job, recipe, building or resource names a research topic (the document lists eleven
                 topics and says nowhere what research is)
    appointment  a job the player appoints for a wage (`appointed`): it wants coin and the player's hand
    coin         the resource `coin` itself, and what is made from or sold for it

It says nothing about how much work a thing is, nor whether the build's rules for a thing it "has" are
the document's: docs/design/Mechanics_crosswalk.md says where those differ. The order is a reading aid
for the plan (docs/production/Roadmap.md); the order things are built in is John's.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DOC = os.path.join(ROOT, "docs", "design", "castle_game_data.json")

SECTIONS = ("jobs", "skills", "resources", "zones", "buildings", "flora", "fauna", "deposits", "recipes")
SYSTEMS = ("research", "appointment", "coin")


def load():
    with open(DOC, encoding="utf-8") as f:
        doc = json.load(f)
    sys.path.insert(0, HERE)
    sys.dont_write_bytecode = True        # (nothing left beside the tools)
    import mechanics_ties                 # the ties as src/castle-rows.ads has them (until 2026-12-08: the map)
    return doc, mechanics_ties.read()


def built_ids(mp):
    """section -> ids the build has a thing for; a leading '~' (in the world only, unused) is not built."""
    have = {s: set() for s in SECTIONS}
    world = {s: set() for s in SECTIONS}

    def put(default, target):
        if target is None:
            return
        if isinstance(target, list):
            for t in target:
                put(default, t)
            return
        sec, tid = (target.split(":", 1) if ":" in target else (default, target))
        if tid.startswith("~"):
            world[sec].add(tid[1:])
        else:
            have[sec].add(tid)

    for e in mp["enumerations"]:
        for target in e["map"].values():
            put(e["section"], target)
    for sec, lst in mp["built_otherwise"].items():
        if sec in have:
            for t in lst:
                put(sec, t)
    return have, world


def main():
    verbose = "-v" in sys.argv
    tsv = "--tsv" in sys.argv
    doc, mp = load()
    have, world = built_ids(mp)

    by = {s: {x["id"]: x for x in doc[s]} for s in SECTIONS}
    tiers = {str(t["tier"]): t for t in doc["construction_tiers"]}

    # What comes on the carts and on every back at the start: the document's own start.
    start = set()
    gs = doc["game_start"]
    for cart in gs["provisions"]["carts"]:
        start.update(cart["contents"])
    start.update(k for k in gs["personal_kit"]["everyone"])
    start.update(("horse", "cart"))

    makers = {}      # resource -> recipes that make it
    for r in doc["recipes"]:
        for out in r["outputs"]:
            makers.setdefault(out, []).append(r["id"])
    yields = {}      # resource -> world sources that yield it with no recipe
    for sec in ("flora", "fauna", "deposits"):
        for x in doc[sec]:
            for k in ("yields", "products", "resource", "resources"):
                v = x.get(k)
                if isinstance(v, dict):
                    v = list(v)
                if isinstance(v, str):
                    v = [v]
                for res in v or []:
                    yields.setdefault(res, []).append((sec, x["id"]))

    def node(sec, tid):
        return sec + ":" + tid

    wave = {}
    for sec in SECTIONS:
        for tid in have[sec]:
            wave[node(sec, tid)] = 0
    for tid in start:
        if tid in by["resources"]:
            wave.setdefault(node("resources", tid), 0)
    # The world's own things the generator already makes are there to be used: wave 0 as sources.
    # (Not the things themselves: clay in the ground is not clay in the stores until somebody digs it.)
    for sec in ("flora", "fauna", "deposits"):
        for tid in world[sec]:
            wave.setdefault(node(sec, tid), 0)

    def needs(sec, x):
        """A list of alternatives: each entry is a list of nodes, any one of which will do."""
        out = []
        systems = set()
        if sec == "jobs":
            if x.get("from"):
                out.append([node("jobs", j) for j in x["from"]])
            for sk in x.get("requires", {}):
                out.append([node("skills", sk)])
            wa = x.get("works_at") or {}
            if wa.get("building"):
                out.append([node("buildings", wa["building"])])
            if wa.get("zone"):
                out.append([node("zones", wa["zone"])])
            for k in x.get("kit", []):
                if k in by["resources"]:
                    out.append([node("resources", k)])
            if x.get("research"):
                systems.add("research")
            if x.get("appointed"):
                systems.add("appointment")
        elif sec == "buildings":
            out.append([node("zones", x["zone"])])
            t = tiers[min(x["tiers"], key=int)]
            for m in t["materials"]:
                out.append([node("resources", m)])
            out.append([node("jobs", j) for j in t["built_by"]])
            # Its furniture is not counted as needed for it to stand: a recipe that wants a forge or a
            # loom says so itself, and several workshops' furniture is made only in that workshop
            # (listed at the end as the document's own loops).
            if x.get("research"):
                systems.add("research")
        elif sec == "recipes":
            if x["job"] != "self":
                out.append([node("jobs", x["job"])])
            if x.get("at") and x["at"] in by["buildings"]:
                out.append([node("buildings", x["at"])])
            for slot in list(x["inputs"]) + list(x.get("requires", {})):
                alts = [a for a in slot.split("|")]
                if "coin" in alts:
                    systems.add("coin")
                    continue
                out.append([node("resources", a) for a in alts if a in by["resources"]]
                           or [node("resources", alts[0])])
            src = x.get("source")
            if src:
                for s2 in ("flora", "fauna", "deposits", "zones", "buildings"):
                    if src in by.get(s2, {}):
                        out.append([node(s2, src)])
                        break
            if x.get("research"):
                systems.add("research")
        elif sec == "resources":
            if x["id"] == "coin":
                systems.add("coin")
            alts = [node("recipes", r) for r in makers.get(x["id"], [])]
            if not alts:     # what nothing makes may still be had from the world as it stands
                alts = [node(s2, i) for s2, i in yields.get(x["id"], [])]
            if alts:
                out.append(alts)
            if x.get("research"):
                systems.add("research")
        return out, systems

    # Zones, skills and the world's plants, animals and deposits are made by nothing in the document:
    # each is new work of its own, counted as needing nothing (wave 1 when not built).
    todo = {}
    for sec in SECTIONS:
        for tid, x in by[sec].items():
            n = node(sec, tid)
            if n not in wave:
                todo[n] = (sec, x)

    blocked = {}     # node -> systems it waits for
    waits = {}       # node -> what it still waits for when nothing more moves
    n_wave = 0
    while todo:
        n_wave += 1
        moved = []
        for n, (sec, x) in todo.items():
            need, systems = needs(sec, x)
            if systems:
                blocked[n] = systems
                continue
            if all(any(a in wave and wave[a] < n_wave for a in alts) for alts in need):
                moved.append(n)
        if not moved:
            break
        for n in moved:
            wave[n] = n_wave
            del todo[n]
    # What is left waits on a system, directly or through something that does.
    for n, (sec, x) in todo.items():
        need, systems = needs(sec, x)
        waits[n] = sorted(systems) + [" or ".join(a.split(":", 1)[1] for a in alts)
                                      for alts in need
                                      if not any(a in wave for a in alts)]

    def w(sec, tid):
        return wave.get(node(sec, tid))

    def root_systems(n, seen=None):
        """The systems a thing left over waits for, followed through what it needs."""
        seen = seen or set()
        if n in seen or n in wave:
            return set()
        seen.add(n)
        sec, tid = n.split(":", 1)
        if tid not in by.get(sec, {}):
            return set()
        need, systems = needs(sec, by[sec][tid])
        out = set(systems)
        for alts in need:
            if any(a in wave for a in alts):
                continue
            subs = [root_systems(a, seen) for a in alts]
            common = set.union(*subs) if subs else set()
            out |= common
        return out

    jobs = doc["jobs"]
    if tsv:
        print("job\tclass\tbranch\twave\twaits_for")
        for j in jobs:
            n = node("jobs", j["id"])
            wv = wave.get(n)
            print("\t".join([j["id"], j["class"], j["branch"],
                             "" if wv is None else str(wv),
                             "" if wv is not None else ",".join(sorted(root_systems(n)) or ["?"])]))
        return 0

    print("%s, version %s" % (doc["meta"]["name"], doc["meta"]["version"]))
    print("Wave 0 is what the build has a thing for or what comes on the carts at the start;")
    print("a wave is one step along the document's own chains from there (the script's header).\n")

    counts = {}
    for sec in SECTIONS:
        row = {}
        for tid in by[sec]:
            wv = w(sec, tid)
            row[wv] = row.get(wv, 0) + 1
        counts[sec] = row
    top = max(v for v in wave.values())
    print("How many of each section fall in each wave ('sys': waits for research, appointment or coin):")
    print("  %-10s %s  sys" % ("", " ".join("%4d" % i for i in range(top + 1))))
    for sec in SECTIONS:
        row = counts[sec]
        print("  %-10s %s %4d" % (sec, " ".join("%4d" % row.get(i, 0) for i in range(top + 1)),
                                  row.get(None, 0)))
    print()

    branches = []
    for j in jobs:
        if j["branch"] not in branches:
            branches.append(j["branch"])
    print("The jobs, branch by branch (the document's `branch`), in the order of their waves:")
    for b in branches:
        print("\n  %s" % b)
        rows = [j for j in jobs if j["branch"] == b]
        rows.sort(key=lambda j: (wave.get(node("jobs", j["id"]), 99), j["id"]))
        for j in rows:
            n = node("jobs", j["id"])
            wv = wave.get(n)
            wa = j.get("works_at") or {}
            place = wa.get("building") or wa.get("zone") or "-"
            if wv is None:
                tag = "sys: " + ", ".join(sorted(root_systems(n)) or ["?"])
            else:
                tag = "wave %d" % wv
            print("    %-18s %-8s at %-20s %s" % (j["id"], j["class"], place, tag))

    # A workshop whose furniture only its own occupant makes, in it: who makes the first one?
    loops = []
    for b in doc["buildings"]:
        for f in b.get("furniture", []):
            rs = [by["recipes"][r] for r in makers.get(f, [])]
            if rs and all(r.get("at") == b["id"] or r["job"] in (b.get("jobs") or []) for r in rs):
                loops.append((b["id"], f, ", ".join(r["id"] for r in rs)))
    left = sorted(n for n in todo if not root_systems(n))
    print("\nThe document's own loops and loose ends (each is a question for the document, not a wave):")
    for b, f, rs in loops:
        print("    %-20s is furnished with %-14s which is made only there or by its own job (%s)"
              % (b, f, rs))
    for n in left:
        print("    %-34s reaches nothing that stands and no system: %s" % (n, "; ".join(waits[n])))

    if verbose:
        print("\nEverything not of wave 0, with what it needs:")
        for sec in ("zones", "buildings", "jobs", "recipes", "resources", "flora", "fauna", "deposits",
                    "skills"):
            print("\n  %s" % sec)
            rows = sorted(by[sec], key=lambda t: (wave.get(node(sec, t), 99), t))
            for tid in rows:
                n = node(sec, tid)
                wv = wave.get(n)
                if wv == 0:
                    continue
                need, systems = needs(sec, by[sec][tid])
                txt = "; ".join(" or ".join(a.split(":", 1)[1] for a in alts) for alts in need)
                if wv is None:
                    tag = "sys(%s)" % ",".join(sorted(root_systems(n)) or ["?"])
                    left = waits.get(n) or sorted(blocked.get(n, []))
                    txt += "   [waits for: %s]" % ", ".join(left)
                else:
                    tag = "wave %d" % wv
                print("    %-24s %-28s %s" % (tid, tag, txt))
    return 0


if __name__ == "__main__":
    sys.exit(main())
