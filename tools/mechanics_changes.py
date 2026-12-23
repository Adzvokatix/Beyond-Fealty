#!/usr/bin/env python3
"""Changes proposed to John's design document, tried on a copy; applied only on his word.

    tools/mechanics_changes.py                    list the groups and whether each still fits
    tools/mechanics_changes.py --try DIR [G ...]  write a copy with the groups named (default: all)
                                                  into DIR, with a map to match, for
                                                  tools/mechanics_check.py --doc --map
    tools/mechanics_changes.py --apply G [G ...]  change the document itself: ONLY for groups he
                                                  has approved by name; sets the version, the date
                                                  and the changelog entry, and the map with it

(Since 2026-12-08 the map holds only the version the ties were read against and the numbers both
sides state; the ties themselves are src/castle-rows.ads, changed by hand with the document, and
src/castle-design.ads is made again by tools/mechanics_tables.py after an --apply.)

The changes are docs/design/document_changes_proposed.json: groups, each a list of exact string
replacements.  An old string must stand in the document exactly once or nothing is written.  The
document is never loaded and written back as JSON: it is his text, changed only where a string
says (docs/conventions, "his design document").
"""
import datetime
import json
import os
import sys

DOC = "docs/design/castle_game_data.json"
MAP = "tools/mechanics_map.json"
CHG = "docs/design/document_changes_proposed.json"


def replace_once(text, old, new, where):
    n = text.count(old)
    if n != 1:
        sys.exit(f"{where}: the old string stands {n} times, not once: nothing written\n  {old[:120]}")
    return text.replace(old, new)


def build(groups, date):
    c = json.load(open(CHG))
    doc, mp = open(DOC).read(), open(MAP).read()
    lines = []
    for g in c["groups"]:
        if g["id"] not in groups:
            continue
        for i, r in enumerate(g["replacements"], 1):
            doc = replace_once(doc, r["old"], r["new"], f"{g['id']}.{i}")
        for i, r in enumerate(g.get("map", []), 1):
            mp = replace_once(mp, r["old"], r["new"], f"{g['id']}.map.{i}")
        lines.append(g["changelog"])
    v = c["version"]
    doc = replace_once(doc, f'"version": "{v["from"]}",', f'"version": "{v["to"]}",', "version")
    doc = replace_once(doc, f'"date": "{v["date_from"]}",', f'"date": "{date}",', "date")
    entry = ",\n    " + json.dumps(v["to"]) + ": [\n      " + ",\n      ".join(json.dumps(x) for x in lines) + "\n    ]\n  },\n  \"changes_from_source\""
    doc = replace_once(doc, "\n  },\n  \"changes_from_source\"", entry, "changelog")
    mp = replace_once(mp, f'"document_version": "{v["from"]}"', f'"document_version": "{v["to"]}"', "map version")
    json.loads(doc)
    json.loads(mp)
    return doc, mp


args = sys.argv[1:]
c = json.load(open(CHG))
every = [g["id"] for g in c["groups"]]
today = datetime.date.today().isoformat()
if not args:
    text = open(DOC).read()
    for g in c["groups"]:
        fits = all(text.count(r["old"]) == 1 for r in g["replacements"])
        done = json.dumps(g["changelog"]) in text      # (its line stands in the document's changelog)
        state = "applied" if done else "fits" if fits else "DOES NOT FIT"
        print(f"{g['id']:12s} {len(g['replacements'])} replacement(s), {state}: {g['what']}")
elif args[0] == "--try":
    out, groups = args[1], args[2:] or every
    doc, mp = build(groups, today)
    os.makedirs(out, exist_ok=True)
    open(os.path.join(out, "castle_game_data.json"), "w").write(doc)
    open(os.path.join(out, "mechanics_map.json"), "w").write(mp)
    print(f"{', '.join(groups)}: a copy in {out}; the document itself is untouched")
elif args[0] == "--apply" and args[1:]:
    doc, mp = build(args[1:], today)
    open(DOC, "w").write(doc)
    open(MAP, "w").write(mp)
    print(f"{', '.join(args[1:])}: applied to {DOC} and {MAP}; run tools/mechanics_check.py")
else:
    sys.exit(__doc__)
