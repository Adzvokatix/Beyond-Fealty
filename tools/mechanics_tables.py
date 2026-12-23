#!/usr/bin/env python3
"""John's design document made into tables the game is built with (stage 7, its first piece).

    tools/mechanics_tables.py              write src/castle-design.ads from the document
    tools/mechanics_tables.py --check      say whether src/castle-design.ads is what would be written (exit 1 if not)
    tools/mechanics_tables.py --dump       print every row and its links, one a line, read from the document
    tools/mechanics_tables.py --doc PATH --out PATH

Run it from the repository's root when docs/design/castle_game_data.json comes with a new version,
and commit what it writes with the document: the game reads no JSON when it runs.  The document is
John's and nothing here changes it.  A link to an id the document does not have stops it with the
place named (tools/mechanics_check.py says the same of the document against itself).

What is taken: every id, name and link of the document's classes, skills, construction tiers, zones,
buildings, jobs, resources ("things"), flora, fauna, deposits ("sources") and recipes, and the
quantities a row cannot be said without (a recipe's amounts, the level a job requires, a skill's
spill).  By the document's own note every quantity is a placeholder.  What is left out: every
description and note (prose), mechanics.* (needs, wants, how people feel: their own stages), the realm,
and the keys named in LEFT below.  A key of the document that is in neither TAKEN nor LEFT stops
the tool, so nothing he adds to a row is dropped unseen.

tools/design_dump.adb prints the same lines as --dump from the tables as compiled;
tools/design_tables.sh sets the two side by side.
"""
import json
import sys

sys.dont_write_bytecode = True
import mechanics_zones  # noqa: E402

DOC = "docs/design/castle_game_data.json"
OUT = "src/castle-design.ads"
mode = "write"
args = sys.argv[1:]
while args:
    a = args.pop(0)
    if a == "--check":
        mode = "check"
    elif a == "--dump":
        mode = "dump"
    elif a == "--doc":
        DOC = args.pop(0)
    elif a == "--out":
        OUT = args.pop(0)
    else:
        sys.exit(__doc__)

d = json.load(open(DOC))


def stop(where, what):
    sys.exit(f"mechanics_tables.py: {where}: {what}")


# ---------------------------------------------------------------- every key known: taken, or left out by name
#
# A key of the document that is in neither list stops the tool: nothing he adds is dropped unseen.

TAKEN = {
    "classes": "id name tier paid housing",
    "skills": "id name spillover master_needs",
    "construction_tiers": "tier id name materials built_by for",
    "zones": "id name kind designated_by buildings node upgrade_materials",
    "buildings": "id name zone also_in function jobs tiers occupants capacity furniture furnishing_slots "
                 "houses_livestock built_by materials research noxious proposed",
    "jobs": "id name plain legacy class branch opening_job from reverts_to works_at alt_works_at trains requires "
            "kit max_grade research appointed wage arrives_at_start",
    "resources": "id name legacy category stored_in perishable graded research proposed",
    "flora": "id name yields worked_by",
    "fauna": "id name yields",
    "deposits": "id name yields worked_by zone",
    "recipes": "id job at source inputs outputs requires optional_inputs grade season research irrigation",
}
LEFT = {      # prose, and what belongs to a later stage's own table
    "classes": "role assigned_by drafted_from needs wants want_grade notes estate",
    "skills": "covers",
    "construction_tiers": "features",
    "zones": "purpose rules depth_stages crossings upgrades",
    "buildings": "notes stores placement effect",
    "jobs": "description posts services hidden_role",
    "resources": "notes grade_research",
    "flora": "habitat protected_by_default regrow_days notes proposed",
    "fauna": "domesticates_to hostile habitat behaviour proposed",
    "deposits": "surface_start notes follows min_stage",
    "recipes": "notes effect",
}
for sec in TAKEN:
    for x in d[sec]:
        unknown = set(x) - set(TAKEN[sec].split()) - set(LEFT[sec].split())
        if unknown:
            stop(f"{sec}.{x.get('id', '?')}", "a key the tables neither take nor leave out by name: " + ", ".join(sorted(unknown))
                 + " (add it to TAKEN or LEFT in tools/mechanics_tables.py)")

# ---------------------------------------------------------------- the sections and their ids

GRADES = ["rough", "improved", "intricate"]
SEASON_WORDS = sorted({r["season"] for r in d["recipes"] if "season" in r})
SOURCE_KINDS = ["flora", "fauna", "deposits"]

ids = {
    "class": [x["id"] for x in d["classes"]],
    "skill": [x["id"] for x in d["skills"]],
    "zone": [x["id"] for x in d["zones"]],
    "role": mechanics_zones.ROLES,
    "building": [x["id"] for x in d["buildings"]],
    "job": [x["id"] for x in d["jobs"]],
    "thing": [x["id"] for x in d["resources"]],
    "source": [x["id"] for s in SOURCE_KINDS for x in d[s]],
    "recipe": [x["id"] for x in d["recipes"]],
    "branch": sorted({x["branch"] for x in d["jobs"]}),
    "use": sorted({f for b in d["buildings"] for f in b["function"]}),
    "category": sorted({x["category"] for x in d["resources"]}),
    "store": sorted({x["stored_in"] for x in d["resources"]}),
    "research": sorted({x["research"] for s in ["jobs", "resources", "recipes", "buildings"]
                        for x in d[s] if "research" in x}),
    "grade": GRADES,
}
for kind, lst in ids.items():
    if len(set(lst)) != len(lst):
        stop(kind, "an id is there twice")
have = {k: set(v) for k, v in ids.items()}


def known(where, kind, value):
    if value not in have[kind]:
        stop(where, f"'{value}' is no {kind} of the document")
    return value


def in_order(kind, values):
    """A set of ids, in the document's own order."""
    values = set(values)
    return [i for i in ids[kind] if i in values]


def slots(where, table):
    """A recipe's inputs, outputs or needs: (the things any one of which fills the slot, how many)."""
    out = []
    for key, n in table.items():
        if not isinstance(n, int) or n < 1:
            stop(where, f"the amount of '{key}' is not a whole number above nought")
        out.append((in_order("thing", [known(where, "thing", a) for a in key.split("|")]), n))
    return out


# ---------------------------------------------------------------- the rows

rows = {k: [] for k in ["class", "skill", "tier", "zone", "building", "job", "thing", "source", "recipe"]}

for x in d["classes"]:
    w = "classes." + x["id"]
    rows["class"].append(dict(id=x["id"], name=x["name"], tier=x["tier"] or 0, paid=x["paid"],
                              housing=known(w, "building", x["housing"])))

for x in d["skills"]:
    w = "skills." + x["id"]
    spill = {}
    for k, v in x["spillover"].items():
        pct = round(v * 100)
        if abs(pct - v * 100) > 1e-6 or pct <= 0:
            stop(w, f"the spill into '{k}' is not a whole number of hundredths above nought")
        spill[known(w, "skill", k)] = pct
    rows["skill"].append(dict(id=x["id"], name=x["name"], spill=spill, capped="master_needs" in x))

for x in d["construction_tiers"]:
    w = "construction_tiers." + x["id"]
    if not 1 <= x["tier"] <= 5:
        stop(w, "a tier outside 1 to 5")
    rows["tier"].append(dict(tier=x["tier"], id=x["id"], name=x["name"],
                             materials=in_order("thing", [known(w, "thing", m) for m in x["materials"]]),
                             built_by=in_order("job", [known(w, "job", j) for j in x["built_by"]]),
                             for_class=in_order("class", [known(w, "class", c) for c in x["for"]])))
if [t["tier"] for t in rows["tier"]] != [1, 2, 3, 4, 5]:
    stop("construction_tiers", "not the five tiers in order")

for x in d["zones"]:
    w = "zones." + x["id"]
    if error := mechanics_zones.node_error(x):
        stop(w, error)
    role = known(w, "role", x["kind"])
    node = x.get("node", {})
    rows["zone"].append(dict(
        id=x["id"], name=x["name"], role=role, by_player=x["designated_by"] == "player",
        buildings=in_order("building", [known(w, "building", b) for b in x["buildings"]]),
        node_name=node.get("name", ""),
        stores=in_order("thing", [known(w, "thing", t) for t in node.get("stores", [])]),
        work=in_order("job", [known(w, "job", j) for j in node.get("work", [])]),
        grows=in_order("building", [known(w, "building", b) for b in node.get("grows", [])]),
        upgrade_materials=in_order("thing", [known(w, "thing", t) for t in x.get("upgrade_materials", [])])))

for x in d["buildings"]:
    w = "buildings." + x["id"]
    occ = x.get("occupants")
    if occ not in (None, "player") and occ not in have["class"]:
        stop(w, f"occupants '{occ}' is no class")
    tiers = {}
    for k, v in x["tiers"].items():
        if not 1 <= int(k) <= 5:
            stop(w, "a tier outside 1 to 5")
        tiers[int(k)] = v
    rows["building"].append(dict(
        id=x["id"], name=x["name"], zone=known(w, "zone", x["zone"]),
        also_in=in_order("zone", [known(w, "zone", z) for z in x.get("also_in", [])]),
        uses=in_order("use", x["function"]),
        jobs=in_order("job", [known(w, "job", j) for j in x.get("jobs", [])]),
        tiers=tiers,
        occupants=occ if occ in have["class"] else None, players=occ == "player",
        capacity=x.get("capacity", 0),
        furniture=in_order("thing", [known(w, "thing", f) for f in x.get("furniture", [])]),
        wanted=in_order("thing", [known(w, "thing", f) for f in x.get("furnishing_slots", [])]),
        livestock=in_order("thing", [known(w, "thing", f) for f in x.get("houses_livestock", [])]),
        built_by=known(w, "job", x["built_by"]) if "built_by" in x else None,
        materials=in_order("thing", [known(w, "thing", m) for m in x.get("materials", [])]),
        research=known(w, "research", x["research"]) if "research" in x else None,
        noxious=x.get("noxious", False), proposed=x.get("proposed", False)))

for x in d["jobs"]:
    w = "jobs." + x["id"]
    at = x["works_at"]
    if set(at) - {"building", "zone"}:
        stop(w, "works_at names something that is neither a building nor a zone")
    need = {}
    for k, v in x["requires"].items():
        if not isinstance(v, int) or not 1 <= v <= 20:
            stop(w, f"the level of '{k}' it requires is not 1 to 20")
        need[known(w, "skill", k)] = v
    if x.get("max_grade") not in (None, *GRADES):
        stop(w, "max_grade is no grade")
    rows["job"].append(dict(
        id=x["id"], name=x["name"], plain=x["plain"], legacy=x.get("legacy", ""),
        cls=known(w, "class", x["class"]), branch=x["branch"], opening=x.get("opening_job", False),
        rises_from=in_order("job", [known(w, "job", j) for j in x["from"]]),
        reverts_to=known(w, "job", x["reverts_to"]) if x["reverts_to"] else None,
        at_building=known(w, "building", at["building"]) if "building" in at else None,
        also_at=in_order("building", [known(w, "building", b) for b in x.get("alt_works_at", [])]),
        at_zone=known(w, "zone", at["zone"]) if "zone" in at else None,
        trains=known(w, "skill", x["trains"]), requires=need,
        kit=in_order("thing", [known(w, "thing", k) for k in x.get("kit", [])]),
        max_grade=x.get("max_grade"),
        research=known(w, "research", x["research"]) if "research" in x else None,
        appointed=x.get("appointed", False), wage=x.get("wage", False),
        arrives=x.get("arrives_at_start", False)))

for x in d["resources"]:
    w = "resources." + x["id"]
    rows["thing"].append(dict(
        id=x["id"], name=x["name"], legacy=x.get("legacy", ""), category=x["category"],
        stored_in=x["stored_in"], perishable=x.get("perishable", False), graded=x.get("graded", False),
        research=known(w, "research", x["research"]) if "research" in x else None,
        proposed=x.get("proposed", False)))

for s in SOURCE_KINDS:
    for x in d[s]:
        w = s + "." + x["id"]
        rows["source"].append(dict(
            id=x["id"], name=x["name"], kind=s,
            yields=in_order("thing", [known(w, "thing", y) for y in x["yields"]]),
            worked_by=in_order("job", [known(w, "job", j) for j in x.get("worked_by", [])]),
            zone=known(w, "zone", x["zone"]) if "zone" in x else None))

for x in d["recipes"]:
    w = "recipes." + x["id"]
    if x.get("grade") not in (None, *GRADES):
        stop(w, "grade is no grade")
    rows["recipe"].append(dict(
        id=x["id"], job=None if x["job"] == "self" else known(w, "job", x["job"]), by_self=x["job"] == "self",
        at=known(w, "building", x["at"]) if "at" in x else None,
        source=known(w, "source", x["source"]) if "source" in x else None,
        inputs=slots(w, x["inputs"]), outputs=slots(w, x["outputs"]),
        needs=slots(w, x.get("requires", {})), optional=slots(w, x.get("optional_inputs", {})),
        grade=x.get("grade"), season=x.get("season", ""),
        research=known(w, "research", x["research"]) if "research" in x else None,
        irrigated=x.get("irrigation", False)))

# a skill's scale and its ranks (mechanics.skills: the one part of mechanics.* the tables take)
sk = d["mechanics"]["skills"]
if sk["scale"] != [0, 20]:
    stop("mechanics.skills.scale", "not 0 to 20: Skill_Level in the tables is")
ranks = []
for x in sk["ranks"]:
    w = "mechanics.skills.ranks." + x["id"]
    if x.get("grade") not in (None, *GRADES):
        stop(w, "its grade is no grade")
    if set(x) - {"id", "range", "grade", "meaning"}:
        stop(w, "a key the tables neither take nor leave out by name")
    ranks.append(dict(id=x["id"], lo=x["range"][0], hi=x["range"][1], grade=x.get("grade")))
if ranks[0]["lo"] != 0 or ranks[-1]["hi"] != 20 or any(a["hi"] + 1 != b["lo"] for a, b in zip(ranks, ranks[1:])):
    stop("mechanics.skills.ranks", "the ranks do not cover 0 to 20 one after another")
ids["rank"] = [r["id"] for r in ranks]
have["rank"] = set(ids["rank"])

MAX = dict(inputs=max(len(r["inputs"]) for r in rows["recipe"]), outputs=max(len(r["outputs"]) for r in rows["recipe"]),
           needs=max(len(r["needs"]) for r in rows["recipe"]), optional=max(len(r["optional"]) for r in rows["recipe"]))

for kind in ["class", "skill", "tier", "zone", "building", "job", "thing", "source"]:
    for r in rows[kind]:
        for key in ("name", "plain", "legacy", "node_name"):
            v = r.get(key, "")
            if not v.isascii() or '"' in v or "\n" in v:
                stop(f"{kind}.{r['id']}", f"its {key} has a character the tables do not take")
for b in rows["building"]:
    for v in b["tiers"].values():
        if not v.isascii() or '"' in v:
            stop("buildings." + b["id"], "a tier's name has a character the tables do not take")
for w_ in SEASON_WORDS:
    if not w_.isascii() or '"' in w_:
        stop("recipes", "a season has a character the tables do not take")

# ---------------------------------------------------------------- the dump (tools/design_dump.adb prints the same)


def lst(values):
    return " ".join(values) if values else "-"


def opt(value):
    return value if value else "-"


def yes(flag, word):
    return " " + word if flag else ""


def slot_text(sl):
    return lst([f"{n}x{'|'.join(any_of)}" for any_of, n in sl])


def dump():
    out = [f"version {d['meta']['version']}"]
    out.append("counts " + " ".join(f"{k} {len(rows[k])}" for k in
                                    ["class", "skill", "tier", "zone", "building", "job", "thing", "source", "recipe"]))
    for r in rows["class"]:
        out.append(f"class {r['id']} | {r['name']} | tier {r['tier']} | housing {r['housing']} |{yes(r['paid'], 'paid')}")
    for r in rows["skill"]:
        out.append(f"skill {r['id']} | {r['name']} | spill "
                   + lst([f"{k}:{r['spill'][k]}" for k in ids['skill'] if k in r['spill']]) + f" |{yes(r['capped'], 'capped')}")
    for r in ranks:
        out.append(f"rank {r['id']} | {r['lo']} to {r['hi']} | grade {opt(r['grade'])}")
    for r in rows["tier"]:
        out.append(f"tier {r['tier']} {r['id']} | {r['name']} | of {lst(r['materials'])} | by {lst(r['built_by'])} "
                   f"| for {lst(r['for_class'])}")
    for r in rows["zone"]:
        out.append(f"zone {r['id']} | {r['name']} | buildings {lst(r['buildings'])} |{yes(r['by_player'], 'player')}"
                   f" | role {r['role']} | node {opt(r['node_name'])} | stores {lst(r['stores'])}"
                   f" | work {lst(r['work'])} | grows {lst(r['grows'])} | upgrades {lst(r['upgrade_materials'])}")
    for r in rows["building"]:
        out.append(
            f"building {r['id']} | {r['name']} | zone {r['zone']} | also {lst(r['also_in'])} | uses {lst(r['uses'])} "
            f"| jobs {lst(r['jobs'])} | tiers " + lst([f"{t}:{r['tiers'][t]}" for t in sorted(r['tiers'])])
            + f" | occupants {opt(r['occupants'])} | capacity {r['capacity']} | furniture {lst(r['furniture'])} "
            f"| wanted {lst(r['wanted'])} | livestock {lst(r['livestock'])} | by {opt(r['built_by'])} "
            f"| of {lst(r['materials'])} "
            f"| research {opt(r['research'])} |{yes(r['players'], 'players')}{yes(r['noxious'], 'noxious')}"
            f"{yes(r['proposed'], 'proposed')}")
    for r in rows["job"]:
        out.append(
            f"job {r['id']} | {r['name']} | {r['plain']} | {opt(r['legacy'])} | class {r['cls']} | branch {r['branch']} "
            f"| from {lst(r['rises_from'])} | reverts {opt(r['reverts_to'])} | at {opt(r['at_building'])} "
            f"| also {lst(r['also_at'])} | zone {opt(r['at_zone'])} | trains {r['trains']} | requires "
            + lst([f"{k}:{r['requires'][k]}" for k in ids['skill'] if k in r['requires']])
            + f" | kit {lst(r['kit'])} | grade {opt(r['max_grade'])} | research {opt(r['research'])} "
            f"|{yes(r['opening'], 'opening')}{yes(r['appointed'], 'appointed')}{yes(r['wage'], 'wage')}"
            f"{yes(r['arrives'], 'arrives')}")
    for r in rows["thing"]:
        out.append(f"thing {r['id']} | {r['name']} | {opt(r['legacy'])} | {r['category']} | in {r['stored_in']} "
                   f"| research {opt(r['research'])} |{yes(r['perishable'], 'perishable')}{yes(r['graded'], 'graded')}"
                   f"{yes(r['proposed'], 'proposed')}")
    for r in rows["source"]:
        out.append(f"source {r['id']} | {r['name']} | {r['kind']} | yields {lst(r['yields'])} "
                   f"| by {lst(r['worked_by'])} | zone {opt(r['zone'])}")
    for r in rows["recipe"]:
        out.append(
            f"recipe {r['id']} | job {opt(r['job'])} | at {opt(r['at'])} | source {opt(r['source'])} "
            f"| in {slot_text(r['inputs'])} | out {slot_text(r['outputs'])} | needs {slot_text(r['needs'])} "
            f"| optional {slot_text(r['optional'])} | grade {opt(r['grade'])} | season {opt(r['season'])} "
            f"| research {opt(r['research'])} |{yes(r['by_self'], 'self')}{yes(r['irrigated'], 'irrigated')}")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- the Ada

PREFIX = dict(cls="Class", skill="Skill", zone="Zone", building="Bld", job="Job", thing="Thing", source="Src",
              recipe="Rec", branch="Branch", use="Use", category="Cat", store="In", research="Res", grade="Grade",
              rank="Rank", role="Role")
PREFIX["class"] = PREFIX["cls"]


def lit(kind, i):
    return PREFIX[kind] + "_" + "_".join(p.capitalize() for p in i.split("_"))


def wrap(items, indent, sep=", ", width=118):
    """Items joined by sep, broken into lines no wider than width."""
    lines, cur = [], ""
    for n, it in enumerate(items):
        piece = it + (sep if n < len(items) - 1 else "")
        if cur and len(indent) + len(cur) + len(piece.rstrip()) > width:
            lines.append(indent + cur.rstrip())
            cur = ""
        cur += piece
    if cur:
        lines.append(indent + cur.rstrip())
    return "\n".join(lines)


def enum(kind, type_name, none=None):
    lits = [lit(kind, i) for i in ids[kind]]
    if none:
        body = wrap([none] + lits, "      ")
        return (f"   type {type_name}_Ref is\n     ({body.lstrip()});\n"
                f"   subtype {type_name}_Id is {type_name}_Ref range {lits[0]} .. {lits[-1]};\n")
    return f"   type {type_name} is\n     ({wrap(lits, '      ').lstrip()});\n"


def set_of(kind, values):
    if not values:
        return "[others => False]"
    if len(values) == len(ids[kind]):
        return "[others => True]"
    return "[" + " | ".join(lit(kind, v) for v in values) + " => True, others => False]"


def ref(kind, value, none):
    return lit(kind, value) if value else none


def boolean(flag):
    return "True" if flag else "False"


def ada_slots(sl, n):
    items = [f"({set_of('thing', any_of)}, {k})" for any_of, k in sl] + ["([others => False], 0)"] * (n - len(sl))
    if n == 1:
        return "[1 => " + items[0] + "]"
    return "[" + ", ".join(items) + "]"


def text_function(name, kind, type_name, pairs, default=None):
    """function Name (X : Type) return String, as a case expression."""
    arms = [f'when {lit(kind, i)} => "{v}"' for i, v in pairs if default is None or v != default]
    if default is not None:
        arms.append(f'when others => "{default}"')
    return (f"   function {name} (X : {type_name}) return String is\n     (case X is\n"
            + wrap(arms, "         ", sep=", ") + ");\n")


def fold(text, indent, width=118):
    """A long line broken after a '|' or a ',' of its own, the rest set in under it."""
    lines = []
    while len(text) > width:
        cut = max(text.rfind(" | ", 0, width), text.rfind(", ", 0, width))
        if cut <= len(indent):
            break
        lines.append(text[:cut + 2].rstrip())
        text = indent + text[cut + 2:].lstrip()
    return "\n".join(lines + [text])


def record(fields, indent="      "):
    """One row's aggregate, a field a line."""
    return "(" + (",\n" + indent + " ").join(
        fold(indent + " " + f"{k} => {v}", indent + "      ").lstrip() for k, v in fields) + ")"


def ada():
    o = []
    add = o.append
    add(f"""--  John's design document as tables: docs/design/castle_game_data.json, version {d['meta']['version']}.
--
--  MADE BY tools/mechanics_tables.py.  Not to be edited: change the document (it is John's), make this
--  again and commit the two together.  tools/mechanics_tables.py --check fails when this file is not
--  what the document gives; tools/design_tables.sh sets the tables as compiled beside the document.
--
--  Every id, name and link of its classes, skills, construction tiers, zones, buildings, jobs, things
--  (its "resources"), sources (its flora, fauna and deposits) and recipes.  A link is typed: a recipe's
--  job is a Job_Id.  The quantities here (a recipe's amounts, the level a job requires, a skill's
--  spill) are the document's placeholders: "All quantities, times and weights are placeholders for
--  structure only."  Its prose, its mechanics.* and its realm are not here.
--
--  Castle.Rows ties what stands in the build to its row here.  Its names are chosen to stand beside
--  Castle's other packages under a use clause (Job_Rows, not Jobs: there is a Castle.Jobs).
--  (Stage 7: docs/production/briefs/Stage_7_brief.md, docs/systems/design.md.)
package Castle.Design with Pure is

   Document_Version : constant String := "{d['meta']['version']}";

   --  The ids, in the document's own order.  A _Ref may be none; an _Id is one of them.
""")
    add(enum("class", "Class", "No_Class"))
    add(enum("skill", "Skill_Id"))
    add(enum("zone", "Zone", "No_Zone"))
    add(enum("building", "Building", "No_Building"))
    add(enum("job", "Job", "No_Job"))
    add(enum("thing", "Thing", "No_Thing"))
    add(enum("source", "Source", "No_Source"))
    add(enum("recipe", "Recipe_Id"))
    add("   --  Small lists the document uses as words.\n")
    add(enum("branch", "Job_Branch"))
    add(enum("role", "Zone_Role"))
    add(enum("use", "Building_Use"))
    add(enum("category", "Thing_Category"))
    add(enum("store", "Store_Place"))
    add(enum("research", "Research", "No_Research"))
    add(enum("grade", "Grade", "No_Grade"))
    add("""   type Source_Kind is (Of_Flora, Of_Fauna, Of_Deposits);
   type Tier_No is range 1 .. 5;
   type Skill_Level is range 0 .. 20;             --  the document's scale of a skill
""")
    add(enum("rank", "Rank_Id"))
    add("   --  The ranks of a skill (mechanics.skills.ranks): the level each begins at, the grade of work it can make.\n"
        "   Rank_From : constant array (Rank_Id) of Skill_Level :=\n     ["
        + ", ".join(f"{lit('rank', r['id'])} => {r['lo']}" for r in ranks) + "];\n"
        "   Rank_Grade : constant array (Rank_Id) of Grade_Ref :=\n     ["
        + ", ".join(f"{lit('rank', r['id'])} => {ref('grade', r['grade'], 'No_Grade')}" for r in ranks) + "];\n"
        "   function Rank_Of (L : Skill_Level) return Rank_Id is\n     ("
        + " ".join(("if" if n == 0 else "elsif") + f" L >= {r['lo']} then {lit('rank', r['id'])}"
                   for n, r in enumerate(reversed(ranks[1:])))
        + f" else {lit('rank', ranks[0]['id'])});\n")
    add("""
   type Class_Set is array (Class_Id) of Boolean with Pack;
   type Zone_Set is array (Zone_Id) of Boolean with Pack;
   type Building_Set is array (Building_Id) of Boolean with Pack;
   type Job_Set is array (Job_Id) of Boolean with Pack;
   type Thing_Set is array (Thing_Id) of Boolean with Pack;
   type Source_Set is array (Source_Id) of Boolean with Pack;
   type Recipe_Set is array (Recipe_Id) of Boolean with Pack;
   type Use_Set is array (Building_Use) of Boolean with Pack;
   type Tier_Set is array (Tier_No) of Boolean with Pack;
   type Skill_Levels is array (Skill_Id) of Skill_Level;
   type Hundredths is array (Skill_Id) of Natural;

   --  One input, output or need of a recipe: N of any one of the things marked ("a|b" in the document).
   type Recipe_Slot is record
      Any : Thing_Set;
      N   : Natural;
   end record;
   No_Slot : constant Recipe_Slot := ([others => False], 0);
   type Recipe_Slots is array (Positive range <>) of Recipe_Slot;

   type Class_Row is record
      Tier    : Natural;                          --  0: none (the clergy)
      Paid    : Boolean;
      Housing : Building_Id;
   end record;

   type Skill_Row is record
      Spill  : Hundredths;                        --  what a hundred of its practice gives each other skill
      Capped : Boolean;                           --  mastery waits for tools or research
   end record;

   type Tier_Row is record
      Materials : Thing_Set;
      Built_By  : Job_Set;
      For_Class : Class_Set;
   end record;

   type Zone_Row is record
      Role              : Zone_Role;
      By_Player         : Boolean;
      Buildings         : Building_Set;
      Stores            : Thing_Set;
      Work              : Job_Set;
      Grows             : Building_Set;
      Upgrade_Materials : Thing_Set;
   end record;

   type Building_Row is record
      Zone      : Zone_Id;
      Also_In   : Zone_Set;
      Uses      : Use_Set;
      Jobs      : Job_Set;
      Tiers     : Tier_Set;
      Occupants : Class_Ref;
      Players   : Boolean;                        --  the player's own
      Capacity  : Natural;                        --  0: not said
      Furniture : Thing_Set;
      Wanted    : Thing_Set;                      --  its furnishing slots
      Livestock : Thing_Set;
      Built_By  : Job_Ref;                        --  where it is not its tier's builder
      Materials : Thing_Set;                      --  where they are not its tier's
      Research  : Research_Ref;
      Noxious   : Boolean;
      Proposed  : Boolean;
   end record;

   type Job_Row is record
      Class       : Class_Id;
      Branch      : Job_Branch;
      Opening     : Boolean;                      --  one the player gives at the start
      Rises_From  : Job_Set;
      Reverts_To  : Job_Ref;
      At_Building : Building_Ref;
      Also_At     : Building_Set;
      At_Zone     : Zone_Ref;
      Trains      : Skill_Id;
      Requires    : Skill_Levels;
      Kit         : Thing_Set;
      Max_Grade   : Grade_Ref;
      Research    : Research_Ref;
      Appointed   : Boolean;
      Wage        : Boolean;
      Arrives     : Boolean;                      --  with the settlers
   end record;

   type Thing_Row is record
      Category   : Thing_Category;
      Stored_In  : Store_Place;
      Perishable : Boolean;
      Graded     : Boolean;
      Research   : Research_Ref;
      Proposed   : Boolean;
   end record;

   type Source_Row is record
      Kind      : Source_Kind;
      Yields    : Thing_Set;
      Worked_By : Job_Set;
      Zone      : Zone_Ref;
   end record;
""")
    add(f"""   type Recipe_Row is record
      Job       : Job_Ref;                        --  none: By_Self
      By_Self   : Boolean;                        --  whoever needs it makes or fetches it
      At_Place  : Building_Ref;
      Source    : Source_Ref;
      Inputs    : Recipe_Slots (1 .. {MAX['inputs']});
      Outputs   : Recipe_Slots (1 .. {MAX['outputs']});
      Needs     : Recipe_Slots (1 .. {MAX['needs']});              --  tools and fixtures, not used up
      Optional  : Recipe_Slots (1 .. {MAX['optional']});
      Grade     : Grade_Ref;
      Research  : Research_Ref;
      Irrigated : Boolean;
   end record;

""")
    # the tables
    add("   Class_Rows : constant array (Class_Id) of Class_Row :=\n     [" + ",\n      ".join(
        f"{lit('class', r['id'])} => ({r['tier']}, {boolean(r['paid'])}, {lit('building', r['housing'])})"
        for r in rows["class"]) + "];\n\n")

    def spill(r):
        if not r["spill"]:
            return "[others => 0]"
        return "[" + ", ".join(f"{lit('skill', k)} => {r['spill'][k]}" for k in ids["skill"] if k in r["spill"]) \
            + ", others => 0]"
    add("   Skill_Rows : constant array (Skill_Id) of Skill_Row :=\n     [" + ",\n      ".join(
        f"{lit('skill', r['id'])} =>\n        (" + wrap([spill(r), boolean(r['capped'])], "         ").lstrip() + ")"
        for r in rows["skill"]) + "];\n\n")
    add("   Tier_Rows : constant array (Tier_No) of Tier_Row :=\n     [" + ",\n      ".join(
        f"{r['tier']} =>\n        " + record([("Materials", set_of("thing", r["materials"])),
                                              ("Built_By", set_of("job", r["built_by"])),
                                              ("For_Class", set_of("class", r["for_class"]))], "        ")
        for r in rows["tier"]) + "];\n\n")
    add("   Zone_Rows : constant array (Zone_Id) of Zone_Row :=\n     [" + ",\n      ".join(
        f"{lit('zone', r['id'])} =>\n        " + record([
            ("Role", lit("role", r["role"])), ("By_Player", boolean(r["by_player"])),
            ("Buildings", set_of("building", r["buildings"])), ("Stores", set_of("thing", r["stores"])),
            ("Work", set_of("job", r["work"])), ("Grows", set_of("building", r["grows"])),
            ("Upgrade_Materials", set_of("thing", r["upgrade_materials"]))], "        ")
        for r in rows["zone"]) + "];\n\n")
    add("   Building_Rows : constant array (Building_Id) of Building_Row :=\n     [" + ",\n      ".join(
        f"{lit('building', r['id'])} =>\n        " + record([
            ("Zone", lit("zone", r["zone"])), ("Also_In", set_of("zone", r["also_in"])),
            ("Uses", set_of("use", r["uses"])), ("Jobs", set_of("job", r["jobs"])),
            ("Tiers", "[others => True]" if len(r["tiers"]) == 5 else
             "[" + " | ".join(str(t) for t in sorted(r["tiers"])) + " => True, others => False]"),
            ("Occupants", ref("class", r["occupants"], "No_Class")), ("Players", boolean(r["players"])),
            ("Capacity", str(r["capacity"])), ("Furniture", set_of("thing", r["furniture"])),
            ("Wanted", set_of("thing", r["wanted"])), ("Livestock", set_of("thing", r["livestock"])),
            ("Built_By", ref("job", r["built_by"], "No_Job")), ("Materials", set_of("thing", r["materials"])),
            ("Research", ref("research", r["research"], "No_Research")),
            ("Noxious", boolean(r["noxious"])), ("Proposed", boolean(r["proposed"]))], "        ")
        for r in rows["building"]) + "];\n\n")

    def levels(r):
        if not r["requires"]:
            return "[others => 0]"
        return "[" + ", ".join(f"{lit('skill', k)} => {r['requires'][k]}" for k in ids["skill"] if k in r["requires"]) \
            + ", others => 0]"
    add("   Job_Rows : constant array (Job_Id) of Job_Row :=\n     [" + ",\n      ".join(
        f"{lit('job', r['id'])} =>\n        " + record([
            ("Class", lit("class", r["cls"])), ("Branch", lit("branch", r["branch"])),
            ("Opening", boolean(r["opening"])), ("Rises_From", set_of("job", r["rises_from"])),
            ("Reverts_To", ref("job", r["reverts_to"], "No_Job")),
            ("At_Building", ref("building", r["at_building"], "No_Building")),
            ("Also_At", set_of("building", r["also_at"])), ("At_Zone", ref("zone", r["at_zone"], "No_Zone")),
            ("Trains", lit("skill", r["trains"])), ("Requires", levels(r)), ("Kit", set_of("thing", r["kit"])),
            ("Max_Grade", ref("grade", r["max_grade"], "No_Grade")),
            ("Research", ref("research", r["research"], "No_Research")),
            ("Appointed", boolean(r["appointed"])), ("Wage", boolean(r["wage"])),
            ("Arrives", boolean(r["arrives"]))], "        ")
        for r in rows["job"]) + "];\n\n")
    add("   Thing_Rows : constant array (Thing_Id) of Thing_Row :=\n     [" + ",\n      ".join(
        f"{lit('thing', r['id'])} =>\n        (" + ", ".join([
            lit("category", r["category"]), lit("store", r["stored_in"]), boolean(r["perishable"]),
            boolean(r["graded"]), ref("research", r["research"], "No_Research"), boolean(r["proposed"])]) + ")"
        for r in rows["thing"]) + "];\n\n")
    kind_lit = dict(flora="Of_Flora", fauna="Of_Fauna", deposits="Of_Deposits")
    add("   Source_Rows : constant array (Source_Id) of Source_Row :=\n     [" + ",\n      ".join(
        f"{lit('source', r['id'])} =>\n        " + record([
            ("Kind", kind_lit[r["kind"]]), ("Yields", set_of("thing", r["yields"])),
            ("Worked_By", set_of("job", r["worked_by"])), ("Zone", ref("zone", r["zone"], "No_Zone"))], "        ")
        for r in rows["source"]) + "];\n\n")
    add("   Recipe_Rows : constant array (Recipe_Id) of Recipe_Row :=\n     [" + ",\n      ".join(
        f"{lit('recipe', r['id'])} =>\n        " + record([
            ("Job", ref("job", r["job"], "No_Job")), ("By_Self", boolean(r["by_self"])),
            ("At_Place", ref("building", r["at"], "No_Building")), ("Source", ref("source", r["source"], "No_Source")),
            ("Inputs", ada_slots(r["inputs"], MAX["inputs"])), ("Outputs", ada_slots(r["outputs"], MAX["outputs"])),
            ("Needs", ada_slots(r["needs"], MAX["needs"])), ("Optional", ada_slots(r["optional"], MAX["optional"])),
            ("Grade", ref("grade", r["grade"], "No_Grade")), ("Research", ref("research", r["research"], "No_Research")),
            ("Irrigated", boolean(r["irrigated"]))], "        ")
        for r in rows["recipe"]) + "];\n\n")

    # the words
    add("   --  The document's id of each (snake_case), as its cross-references have it.\n")
    for kind, t in [("class", "Class_Id"), ("skill", "Skill_Id"), ("zone", "Zone_Id"), ("building", "Building_Id"),
                    ("job", "Job_Id"), ("thing", "Thing_Id"), ("source", "Source_Id"), ("recipe", "Recipe_Id"),
                    ("branch", "Job_Branch"), ("use", "Building_Use"), ("category", "Thing_Category"),
                    ("store", "Store_Place"), ("role", "Zone_Role"),
                    ("research", "Research_Id"), ("grade", "Grade_Id"), ("rank", "Rank_Id")]:
        add(text_function("Id", kind, t, [(i, i) for i in ids[kind]]))
    add("   function Id (X : Tier_No) return String is\n     (case X is\n" + wrap(
        [f'when {r["tier"]} => "{r["id"]}"' for r in rows["tier"]], "         ") + ");\n")
    add("\n   --  Its name in the game (\"the period-accurate in-game name\").\n")
    for kind, t in [("class", "Class_Id"), ("skill", "Skill_Id"), ("zone", "Zone_Id"), ("building", "Building_Id"),
                    ("job", "Job_Id"), ("thing", "Thing_Id"), ("source", "Source_Id")]:
        add(text_function("Name", kind, t, [(r["id"], r["name"]) for r in rows[kind]]))
    add(text_function("Node_Name", "zone", "Zone_Id", [(r["id"], r["node_name"]) for r in rows["zone"]], default=""))
    add("   function Name (X : Tier_No) return String is\n     (case X is\n" + wrap(
        [f'when {r["tier"]} => "{r["name"]}"' for r in rows["tier"]], "         ") + ");\n")
    add("\n   --  A job's plain name (\"the intuitive label used in tooltips and the serf menu\"), and the name a job\n"
        "   --  or a thing had in his first lists (\"\" where it had none).\n")
    add(text_function("Plain", "job", "Job_Id", [(r["id"], r["plain"]) for r in rows["job"]]))
    add(text_function("Legacy", "job", "Job_Id", [(r["id"], r["legacy"]) for r in rows["job"]], default=""))
    add(text_function("Legacy", "thing", "Thing_Id", [(r["id"], r["legacy"]) for r in rows["thing"]], default=""))
    add("\n   --  What a building is called at a tier it has (\"\" at one it has not).\n")
    arms = []
    for r in rows["building"]:
        inner = ", ".join(f'when {t} => "{r["tiers"][t]}"' for t in sorted(r["tiers"]))
        if len(r["tiers"]) < 5:
            inner += ', when others => ""'
        arms.append(f"when {lit('building', r['id'])} =>\n           (case T is {inner})")
    add("   function Tier_Name (B : Building_Id; T : Tier_No) return String is\n     (case B is\n         "
        + ",\n         ".join(arms) + ");\n")
    add("\n   --  When a recipe is made, in the document's words (\"\" where it does not say).\n")
    add(text_function("Season_Words", "recipe", "Recipe_Id", [(r["id"], r["season"]) for r in rows["recipe"]], default=""))
    add("\nend Castle.Design;\n")
    return "\n".join(x.rstrip("\n") + "\n" for x in o)


if mode == "dump":
    sys.stdout.write(dump())
elif mode == "check":
    want = ada()
    try:
        got = open(OUT).read()
    except FileNotFoundError:
        got = None
    if got != want:
        print(f"{OUT} is not what {DOC} (version {d['meta']['version']}) gives: make it again with "
              "tools/mechanics_tables.py and commit it with the document")
        sys.exit(1)
    print(f"{OUT} is what {DOC} (version {d['meta']['version']}) gives")
else:
    open(OUT, "w").write(ada())
    print(f"wrote {OUT} from {DOC} (version {d['meta']['version']}): "
          + ", ".join(f"{len(rows[k])} {k}{'es' if k == 'class' else 's'}" for k in
                      ["class", "skill", "tier", "zone", "building", "job", "thing", "source", "recipe"]))
