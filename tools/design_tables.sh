#!/bin/bash
# John's design document as tables (stage 7, its first piece): src/castle-design.ads is made from
# docs/design/castle_game_data.json by tools/mechanics_tables.py and committed; the game reads
# no JSON when it runs.  Two things, each of which fails this script:
#
# 1. The file committed is what the document gives today, byte for byte (the tool run again:
#    --check).  It is not when the document came with a new version and the tables were not made
#    again, or when the file was edited by hand.
# 2. The tables as compiled say what the document says: every row and every link of it, one a
#    line, printed by the build's own program (design_dump) and by the tool from the document
#    (its dump), set side by side.  A row or a link that the Ada lost or turned is a line here.
#
# 3. What stands in the build is tied to its row (src/castle-rows.ads, written by hand, held by the
#    compiler), and the scripts that count the ties (tools/mechanics_ties.py, for
#    tools/mechanics_check.py and tools/mechanics_order.py) read them as the compiler does: every
#    tie a line, printed by the build (design_dump with its ties asked for) and by the script from
#    the source, set side by side.  Then tools/mechanics_check.py itself: the document against
#    itself, the ties against the document's version, the numbers.
#
# 4. The ladder (src/castle-job_ladder.ads: who may take up a trade, the skill it is taken up by, the
#    building it waits for, read by the colony from the rows through the ties) is the document's:
#    printed by the build (design_dump with its ladder asked for) and read cell by cell against what
#    tools/mechanics_ladder.py makes of the document itself.  A cell marked the row's that is not,
#    and a cell marked the build's own that the document now gives the same, each fail it.
#
# 5. The goods (src/castle-goods.ads: where the stockyard keeps a thing, read by the colony from its
#    row, and what a thing is shown as with no model of its own) are the document's: printed by the
#    build (design_dump with its goods asked for), every thing of the document a line, and set beside
#    what tools/mechanics_goods.py makes of the document itself; and each kind the colony has is kept
#    where its row says, or by the build's own word where that is marked and is not the row's.
#
# 6. The recipes (src/castle-recipes.ads: who makes a recipe and of what in the build's terms, and
#    what the carpenter brings to a shelf's or a barrel's place, read by the colony from the fitting's
#    recipe) are the document's: printed by the build (design_dump with its recipes asked for), every
#    recipe of the document a line, and set beside what tools/mechanics_recipes.py makes of the
#    document itself; and each fitting the carpenter makes is made by a recipe that gives its thing,
#    by the trade its row names, of the kind its row takes, of as many as the row says or by the
#    build's own word where that is marked and is not the row's.
#
# 7. The plans of the buildings that stand (src/castle-buildings.ads) are what they were, to the
#    block, and what the document says of them holds: printed by the build (design_dump with its plans
#    asked for: every block of each plan counted by material and hashed in the order it is laid) and
#    set beside the kept lines (docs/production/reference_runs/building_plans.txt) by
#    tools/mechanics_plans.py, which also holds each plan to its row's first tier (its things are
#    that tier's materials), to the two sizes the document's own words give (the stock-house, the
#    stable) and the storehouse's fittings to the stock-house's furniture.  The document's rows hold
#    no footprint and no door: a plan's form is the build's own.
#
# 8. The zones that stand are the document's where it speaks of them: printed by the build
#    (design_dump with its zones asked for: every zone kind and box with its row and its size, the
#    square, every building with its row's zone) and held by tools/mechanics_zones.py to the ties,
#    to the sizes the document's own words give (the square, the stockpile, the stockyard) and to
#    the zone each building's row is in.  (From 2026-12-09 to 2026-12-10 the square, built fifteen
#    metres by his words, was held to a group drafted to his document and not yet approved, and said
#    so; he approved it, the document is 0.17 and says fifteen, and the script holds the build to the
#    document again.  tools/mechanics_zones.py still takes a copy of the document, --doc, for a draft
#    tried on one.)
#
#   tools/design_tables.sh          BIN=dir for another build's programs
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
python3 tools/mechanics_tables.py --check || { echo "FAIL: the tables committed are not the document's"; exit 1; }
A=$(mktemp); D=$(mktemp)
"$BIN/design_dump" > "$A" 2>&1 || { echo "FAIL: design_dump did not end well: $(tail -n 1 "$A" | cut -c1-160)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_tables.py --dump > "$D" || { echo "FAIL: the document could not be read into rows"; rm -f "$A" "$D"; exit 1; }
if ! cmp -s "$A" "$D"; then
  echo "FAIL: the tables as compiled and the document differ ($(diff "$A" "$D" | grep -c '^[<>]') lines); the first:"
  diff "$A" "$D" | head -n 4 | cut -c1-220
  rm -f "$A" "$D"; exit 1
fi
echo "the tables as compiled say what the document says: $(wc -l < "$A") lines the same ($(sed -n 2p "$A" | cut -d' ' -f2-); $(sed -n 1p "$A"))"
"$BIN/design_dump" --ties > "$A" 2>&1 || { echo "FAIL: design_dump did not print the ties: $(tail -n 1 "$A" | cut -c1-160)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_ties.py --dump > "$D" 2>&1 || { echo "FAIL: the ties could not be read from the source: $(tail -n 1 "$D" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
if ! cmp -s "$A" "$D"; then
  echo "FAIL: the ties as compiled and as the script reads them differ ($(diff "$A" "$D" | grep -c '^[<>]') lines); the first:"
  diff "$A" "$D" | head -n 4 | cut -c1-220
  rm -f "$A" "$D"; exit 1
fi
echo "what stands is tied to its row, and read as compiled: $(grep -c '^tie ' "$A") lines the same, $(grep '^tie ' "$A" | grep -vc ' -$') of them naming a row, $(grep -c '^mark ' "$A") marked the world's only"
"$BIN/design_dump" --ladder > "$A" 2>&1 || { echo "FAIL: design_dump did not print the ladder: $(tail -n 1 "$A" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_ladder.py --check "$A" > "$D" 2>&1 || { cut -c1-240 "$D" | head -n 6; rm -f "$A" "$D"; exit 1; }
cut -c1-400 "$D"
"$BIN/design_dump" --goods > "$A" 2>&1 || { echo "FAIL: design_dump did not print the goods: $(tail -n 1 "$A" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_goods.py --check "$A" > "$D" 2>&1 || { cut -c1-240 "$D" | head -n 6; rm -f "$A" "$D"; exit 1; }
cut -c1-500 "$D"
"$BIN/design_dump" --recipes > "$A" 2>&1 || { echo "FAIL: design_dump did not print the recipes: $(tail -n 1 "$A" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_recipes.py --check "$A" > "$D" 2>&1 || { cut -c1-240 "$D" | head -n 6; rm -f "$A" "$D"; exit 1; }
cut -c1-800 "$D"
"$BIN/design_dump" --plans > "$A" 2>&1 || { echo "FAIL: design_dump did not print the plans: $(tail -n 1 "$A" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_plans.py --check "$A" > "$D" 2>&1 || { cut -c1-400 "$D" | head -n 6; rm -f "$A" "$D"; exit 1; }
cut -c1-700 "$D"
"$BIN/design_dump" --zones > "$A" 2>&1 || { echo "FAIL: design_dump did not print the zones: $(tail -n 1 "$A" | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
python3 tools/mechanics_zones.py --check "$A" > "$D" 2>&1 || { cut -c1-400 "$D" | head -n 6; rm -f "$A" "$D"; exit 1; }
cut -c1-700 "$D"
python3 tools/mechanics_check.py > "$D" 2>&1 || { echo "FAIL: the document's own check: $(grep -v '^$' "$D" | tail -n 2 | cut -c1-200)"; rm -f "$A" "$D"; exit 1; }
echo "the document's own check: $(grep -v '^$' "$D" | tail -n 2 | head -n 1 | cut -c1-120)"
rm -f "$A" "$D"; exit 0
