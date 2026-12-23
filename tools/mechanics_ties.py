#!/usr/bin/env python3
"""What stands in the build tied to its row of John's design document, read from src/castle-rows.ads.

    tools/mechanics_ties.py --dump      every tie a line, as read here (tools/design_tables.sh sets it
                                        beside what the compiled tables say: design_dump --ties)

As a module (tools/mechanics_check.py, tools/mechanics_order.py): read() gives the ties in the shape
tools/mechanics_map.json had them until 2026-12-08, so that what those scripts print did not move:

    {"enumerations": [{"code": "Castle.Colony.Job_Kind", "file": ..., "type": "Job_Kind",
                       "section": "jobs", "map": {"Forester": "woodcutter", "Unassigned": None, ...}}, ...],
     "built_otherwise": {"buildings": ["open_yard", ...], ...}}

A target is an id of the list's own section, or "section:id"; a list where a literal is several
things; None where the build's thing has no row; a leading "~" where the world's generator makes
it and nothing in the colony uses it yet (the _World_Only tables).

The Ada is the source and the compiler holds it (a literal without its row does not compile).  This
only reads it, and stops with the place named at anything it does not understand: the form of
src/castle-rows.ads is kept plain for it (one association a line, "Package.Literal => Row").
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ROWS = os.path.join(ROOT, "src", "castle-rows.ads")
DOC = os.path.join(ROOT, "docs", "design", "castle_game_data.json")
FILES = {"Colony": "src/castle-colony.ads", "Buildings": "src/castle-buildings.ads", "Maps": "src/castle-maps.ads",
         "Blocks": "src/castle-blocks.ads"}
PREFIX = {"Job": "jobs", "Skill": "skills", "Thing": "resources", "Zone": "zones", "Bld": "buildings",
          "Rec": "recipes", "Src": None}
# the section a list's literals are counted under (what mechanics_check.py prints them as)
SECTION = {"Job_Ref": "jobs", "Skill_Id": "skills", "Thing_Ref": "resources", "Zone_Ref": "zones",
           "Building_Ref": "buildings", "Source_Ref": None}
SETS = {"Building_Set": "buildings", "Thing_Set": "resources", "Source_Set": None, "Recipe_Set": "recipes"}


def stop(what):
    sys.exit(f"mechanics_ties.py: src/castle-rows.ads: {what}")


def enumeration(path, name):
    """The literals of a type of the code, in order."""
    text = re.sub(r"--[^\n]*", "", open(os.path.join(ROOT, path)).read())
    mm = re.search(r"\btype\s+" + re.escape(name) + r"\s+is\s*\(([^;()]*?)\)\s*(?:with\b[^;]*)?;", text, re.S)
    if not mm:
        return None
    return [x.strip() for x in mm.group(1).replace("\n", " ").split(",")]


def read(rows=ROWS, doc=DOC):
    d = json.load(open(doc))
    source_section = {x["id"]: s for s in ("flora", "fauna", "deposits") for x in d[s]}

    def row(literal, where):
        """A literal of Castle.Design -> (section, id); None for a No_..."""
        if literal.startswith("No_"):
            return None
        pre, _, rest = literal.partition("_")
        if pre not in PREFIX or not rest:
            stop(f"{where}: '{literal}' is not a row of Castle.Design")
        tid = rest.lower()
        sec = PREFIX[pre] or source_section.get(tid)
        if sec is None:
            stop(f"{where}: '{literal}' is no source of the document")
        return sec, tid

    text = re.sub(r"--[^\n]*", "", open(rows).read())
    tables = []            # (name, package, type, element type, [(choices, value)])
    for mm in re.finditer(r"(\w+)\s*:\s*constant\s+array\s*\(\s*(\w+)\.(\w+)\s*\)\s*of\s+(\w+)\s*:=\s*\[(.*?)\]\s*;",
                          text, re.S):
        name, pkg, typ, elem, body = mm.groups()
        if pkg not in FILES:
            stop(f"{name}: no file known for the package {pkg}")
        entries = []
        for part in body.split(","):
            if "=>" not in part:
                stop(f"{name}: an entry with no '=>': {part.strip()[:60]}")
            left, right = part.split("=>")
            entries.append(([c.strip() for c in left.split("|")], right.strip()))
        tables.append((name, pkg, typ, elem, entries))
    sets = {}
    for mm in re.finditer(r"(\w+)\s*:\s*constant\s+(\w+_Set)\s*:=\s*\[(.*?)\]\s*;", text, re.S):
        name, typ, body = mm.groups()
        if typ not in SETS:
            stop(f"{name}: a set of a kind not known ({typ})")
        members = []
        for part in body.split(","):
            left, right = [x.strip() for x in part.split("=>")]
            if left == "others":
                if right != "False":
                    stop(f"{name}: its others is not False")
                continue
            if right != "True":
                stop(f"{name}: an entry that is not '=> True'")
            members += [c.strip() for c in left.split("|")]
        sets[name] = [row(x, name) for x in members]
    if not tables:
        stop("no table found")

    # each list of the code, in the order it first stands; its tables together
    order, lists = [], {}
    for name, pkg, typ, elem, entries in tables:
        key = (pkg, typ)
        if key not in lists:
            lits = enumeration(FILES[pkg], typ)
            if lits is None:
                stop(f"{name}: the type {typ} is not found in {FILES[pkg]}")
            lists[key] = dict(lits=lits, targets={x: [] for x in lits}, world=set(), section=None, tables=[])
            order.append(key)
        L = lists[key]
        L["tables"].append(name)
        seen = set()
        for choices, value in entries:
            if choices == ["others"]:
                names = [x for x in L["lits"] if x not in seen]
            else:
                names = []
                for c in choices:
                    p, _, x = c.partition(".")
                    if p != pkg or x not in L["targets"]:
                        stop(f"{name}: '{c}' is no literal of {pkg}.{typ}")
                    names.append(x)
            for x in names:
                if x in seen:
                    stop(f"{name}: {x} is there twice")
                seen.add(x)
                if elem == "Boolean":
                    if value == "True":
                        L["world"].add(x)
                    elif value != "False":
                        stop(f"{name}: {x} is neither True nor False")
                else:
                    r = row(value, f"{name}.{x}")
                    if r:
                        L["targets"][x].append(r)
        if seen != set(L["lits"]):
            stop(f"{name}: it does not name every literal of {pkg}.{typ} (the compiler would not take it)")
        if elem != "Boolean" and L["section"] is None:
            L["section"] = SECTION.get(elem) or "sources"
    enums = []
    for pkg, typ in order:
        L = lists[(pkg, typ)]
        section = L["section"]
        if section == "sources":                 # a list of sources is counted under the section most of it is in
            secs = [s for x in L["lits"] for s, _ in L["targets"][x]]
            section = max(set(secs), key=secs.count) if secs else "deposits"
        mp = {}
        for x in L["lits"]:
            ts = [("" if s == section else s + ":") + ("~" if x in L["world"] else "") + t for s, t in L["targets"][x]]
            mp[x] = None if not ts else ts[0] if len(ts) == 1 else ts
        enums.append(dict(code=f"Castle.{pkg}.{typ}", file=FILES[pkg], type=typ, section=section, map=mp,
                          tables=L["tables"]))
    built = {}
    for name, members in sets.items():
        mark = "~" if name.startswith("World_Only") else ""
        for s, t in members:
            built.setdefault(s, []).append(mark + t)
    return dict(enumerations=enums, built_otherwise=built, sets=sets, lists=lists, order=order)


def dump():
    """The lines design_dump --ties prints from the tables as compiled."""
    m = read()
    text = re.sub(r"--[^\n]*", "", open(ROWS).read())
    out = []
    # table by table, in the file's order, every literal of its list in the list's order
    for mm in re.finditer(r"(\w+)\s*:\s*constant\s+array\s*\(\s*(\w+)\.(\w+)\s*\)\s*of\s+(\w+)\s*:=\s*\[(.*?)\]\s*;",
                          text, re.S):
        name, pkg, typ, elem, body = mm.groups()
        value = {}
        lits = m["lists"][(pkg, typ)]["lits"]
        for part in body.split(","):
            left, right = [x.strip() for x in part.split("=>")]
            for c in ([x for x in lits if x not in value] if left == "others" else
                      [c.strip().partition(".")[2] for c in left.split("|")]):
                value[c] = right
        for x in lits:
            v = value[x]
            if elem == "Boolean":
                if v == "True":
                    out.append(f"mark {name} {x.upper()}")
            else:
                out.append(f"tie {name} {x.upper()} " + ("-" if v.startswith("No_") else v.partition("_")[2].lower()))
    d = json.load(open(DOC))                  # (a set has no order of its own: the document's, as the build prints it)
    place = {}
    for sec in ("buildings", "resources", "recipes", "flora", "fauna", "deposits"):
        for n, x in enumerate(d[sec]):
            place[(sec, x["id"])] = (("flora", "fauna", "deposits").index(sec) if sec in ("flora", "fauna", "deposits")
                                     else 0, n)
    for name, members in m["sets"].items():
        out.append(f"also {name} " + (" ".join(t for _, t in sorted(members, key=lambda st: place[st])) or "-"))
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    if sys.argv[1:] == ["--dump"]:
        sys.stdout.write(dump())
    else:
        sys.exit(__doc__)
