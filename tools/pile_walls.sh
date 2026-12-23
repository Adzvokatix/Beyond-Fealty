#!/bin/bash
# A stockpile made one level has its banks walled in stone by the band (2026-12-11, the second piece of his
# word of that day, "The stockpiles are to be flattened now": his settled rule for uneven ground, a bank of
# more than a block is a wall of stone, 2026-11-12; Castle.Colony.Set_Pile_Walls, on by default, acting only
# on a stockpile made one level, the default since the night of 2026-12-11; --no-pile-walls leaves its banks bare;
# the stable's rule of 2026-12-06 made one routine for every zone made level; docs/conventions/zones_meeting.md,
# docs/conventions/stores.md).  Every run here is at the default, the stockpile made one level (until the
# one-level rule was turned on by default, the night of 2026-12-11, each said --pile-flat); its other arms say
# --no-pile-walls, the walls alone off.
#
# **Its walls are stepped as the square's are, in a strip as wide as they have lifts, and the path fills what the
# wall leaves** (the evening of 2026-12-12; his "don't forget the retaining wall is stepped like the sqaure, it is
# the rule for ALL retaining walls" and "You can extend the pathway to fill the gap, and it can be more than
# 1.25m"; Castle.Colony.Set_Wall_Steps, on by default; --no-wall-steps: a strip of one ring, walled sheer, as on
# that morning).  Held at a. and b. beside the rest: it fails unless **no block column of stone at the stockpile's
# edge stands more than a lift, a metre, over one squarely beside it** (colony_run --ring-stats, the line "sheer":
# 44 and 31 with --no-wall-steps, the most 7 and 6 blocks), every block column of its wall has nothing more to dig
# or lay, none stands steeper than a ring a lift, none waits for a path, and every column beyond the wall or where
# none is wanted is laid as a path's ground at the row of the ground straight out beyond it (the line "steps"),
# including the corner at 45 degrees where the second stretch can settle a block lower,
# and unless with --no-wall-steps some stone does stand sheer.  On his hillside (c.), where five lifts are asked
# of three rings and rock stands in the cut, what stands sheer is said and not held.
#
# The tests' colony (thirteen with jobs):
# a. east of the square of the played game (1250 1050, its front to the west: designated a lumber yard, cut
#    seven blocks into the land and filled two, its pathway round it; until the evening of 2026-12-11 the
#    stockpile north of the square, cut eleven, which is refused since: its ground rises three and a half
#    metres across it, Set_Pile_Fall), 14 days: it fails unless, of the
#    stockpile's sides with the land beside more than a block over or under, none shows earth at the end
#    (colony_run --edge-stats: laid stone with its top, or stone and rock), every block of its
#    walls is laid (--wall-stats), **no block column of the strip it keeps for its walls is a path's
#    footpath over stone** (--ring-stats' second line; his "Don't run the pathway over the stone", Set_Pile_Rim,
#    2026-12-12: with --no-pile-rim, the stockpile put down against its paths as before, some are: 92 and 139
#    when written), every block column of its pathway and that strip is laid as path or is a wall's top of
#    stone, but a few at its corners (--ring-stats), the
#    rule's own reading of its ground has nothing to move and nothing left for good (--flat-scan), only the
#    campfire's nine places are closed, thirteen live, and there are no more "can't get there" lines than in
#    the same run with --no-pile-walls; and unless with --no-pile-walls its sides are counted (a few fewer:
#    with no wall to stand in it the strip is its pathway's to tread, at the pathway's height) and most
#    of them are bare earth.
# b. at 45 degrees (lumber_yard.sh's ASLANT: along the square's north-west side, cut six blocks, a verge row
#    between the box and its pathway): the same.
# c. the deepest: his hillside of 2026-11-23 (the game as it was played until 2026-12-09,
#    tools/played_before.sh's options, with its stockpile's pathway and made one level: the same options
#    less --no-pile-ring and --no-pile-flat; and with --no-pile-fall, since the evening of 2026-12-11: its
#    ground rises four and a half metres across it, and it is refused without), cut fifteen blocks or more
#    (sixteen with no strip; fifteen with a strip of one ring, its box a block column further from its path;
#    sixteen with the strip of three rings its stepped walls keep), 14
#    days: it fails unless the cut is fifteen
#    blocks or more, with --no-pile-walls its highest bare bank is fifteen blocks or more (sixteen: with no wall to
#    stand in it the strip is its pathway's to tread, at the pathway's height), and with the rule no side shows
#    earth (walled to its top), every block of its walls is laid and none of its strip is a footpath over
#    stone.
# d. the two orders, at the east site: its ground made level and then every block of its walls laid on the
#    spot (by two later orders of the runner's, pile-ground-now and pile-walls-now: its ground is the band's
#    to make, Set_Pile_Labour, and its walls are asked only beside ground that is made) a
#    quarter of an hour in, before any metre of its pathway is laid; and every stretch of path laid on the
#    spot (paths-now) before any of its ground is made or any block of its walls laid: each fails unless,
#    after 14 days, no side shows earth, every block of its walls is laid and its pathway is laid as path.
#    **A stepped wall waits for its path** (the square's strips wait so): by the first order no block of wall
#    is wanted and none is laid, and it fails if any is; with --no-wall-steps, as on the morning of 2026-12-12,
#    the order lays its walls before any metre of its pathway, and it fails unless some were.
# e. no stone to be had: the band with no porters (nobody brings stone into the stores), stone taken no nearer
#    the stake than five kilometres from its thirtieth hour on (the later order stone-from; its hearth stands by
#    then), and the stockpile put down east of the square an hour later, 3 days: it fails unless its walls are
#    wanted to the end with most of them unlaid (what is left is said), thirteen live, and the band stood
#    "looking for work" no longer (member-minutes, counted each colony second: a colony second is a minute of
#    the game's clock) than in the same run with --no-pile-walls and a tenth: a count of work nobody can do
#    holds nobody (one who finds nothing of it it can do goes on to its own work); and unless the times one
#    turned to them and found nothing it could do are no more than one a member an hour of the game's clock
#    while they are wanted (13 x 41 = 533): one who does is not asked again for two hours of the game's clock
#    (Pile_Wall_Fail, 120 colony seconds; for want of stone ten, Pile_Stone_Fail), so that the search is not
#    made at its every thought.  (That bound fails with those memos cut out of Go_Pile_Wall: 1,359 times for
#    149, 2026-12-11; "looking for work" fell then, to 634, and that bound alone did not see it.)
# f. the east site saved at the first rebuild with stone laid and more still to lay. Resume without
#    repeating the rule switches and compare the state with a straight run on the second day.
# g. in the wood (832 964, one of the fourteen awkward squares of tools/square_sites.sh's part 2: the square of
#    eleven metres with a stockpile on each of its four sides, among trees, the overhaul's other rules held off
#    as that part holds them), 12 days.  What the stepped walls met there on 2026-12-12, each mended that night:
#    a corner of a pathway, further out with the wider strip, came under a bough six and a half metres up and the
#    two stretches that meet there were planned at the bough's height, 13 metres of them never laid (the ground
#    under a line's point is looked for all the way down now, Set_Line_Down; --no-line-down); a tree stood in
#    the strip where the lift that holds a floor up was to stand, and the floor's fill showed bare beside it (it
#    is felled by the band, as one in the box is); and the end of one stockpile's pathway lay over the strip of
#    the next beside a corner of its floor, two blocks under it (the floor's own edge is clad there, as a wall
#    that is not stepped clads it).  It fails unless all four are put down, every stretch of path is laid whole
#    with no block column whose ground was looked for and not found (colony_run --path-stats), no side of any of
#    them more than a block off the land beside shows earth, every block column of their walls has nothing more
#    to dig or lay, none waits, no stone stands sheer for more than a lift, every block of their walls is laid
#    and thirteen live; and unless with --no-line-down some block columns of path have no ground found (214).
# h. a bank of four lifts (the awkward square at 1160 1090 turned, another of the fourteen, a stockpile on each
#    side, 12 days; Set_Deep_Strips, the night of 2026-12-13): the stockpile on its south-east side in a strip
#    of four rings, none of its wall steeper than a ring a lift, none of stone sheer, every block column of its
#    strip beyond its wall laid as a path's ground, every block of its wall laid; and with --no-deep-strips
#    three rings, some of its wall steeper and some stone sheer.  Its own comment has it whole.
#   tools/pile_walls.sh       (some two minutes, release; exits 1 on a failure)
#   --wall-only   reload during stonework in the east
#   --deep-only   the four-lift bank and the old three-ring control
#   CASTLE_SITE_JOBS=4   maps to run concurrently within this script
#   BIN=dir   another build's bin directory (BIN=./bin/debug: range checks and assertions)
cd "$(dirname "$0")/.." || exit 1
source tools/site_runs.sh || exit 1
case ${1:-} in
  ''|--deep-only|--wall-only) ;;
  *) echo "Usage: $0 [--deep-only|--wall-only]" >&2; exit 2 ;;
esac
BIN=${BIN:-./bin}
TMP=$(mktemp -d) || exit 1
BAND="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
NORTH="--square 1222 1050 0 --stockpile-box 1250 1050 6 --lumber-yard 1250 1050"       # (east of the square since 2026-12-11: above)
ASLANT="--square 840 840 1 --stockpile-box 831.4 848.6 1 --lumber-yard 831.4 848.6"
HILL="--no-pile-fall --no-paths-beside --no-cart-roads --square-11 --square 1238 1058 0 --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 --housing-pull 1250 1058 1284 1058 2 --later 24 stable-box 1224.5 1058 2"
WOOD="--no-paths-beside --no-cart-roads --square-11 --square 832 964 0 --stockpile-box 843.7 964.4 6 --stockpile-box 820.3 964.4 2 --stockpile-box 832.4 975.7 0 --stockpile-box 832.4 952.3 4"
DEEP="--no-paths-beside --no-cart-roads --square-11 --square 1160 1090 1 --stockpile-box 1152.24 1097.76 1 --stockpile-box 1167.76 1082.24 5 --stockpile-box 1167.76 1097.76 7 --stockpile-box 1152.24 1082.24 3"
NOSTONE="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 6 --foresters 3 --porters 0 --hunters 3 --cooks 1 --square 1222 1050 0 --later 30 stone-from 5000 --later 31 stockpile-box 1250 1050 6"
STATS="--log-hours 24 --who --edge-stats --flat-scan --ring-stats --box-stats --yard-stats --wall-stats"
FAIL=0

if [[ ${1:-} != --wall-only ]]; then
  run_site deep         $BIN/colony_run $BAND $DEEP --days 12 --log-hours 24 --edge-stats --ring-stats --wall-stats --hands-stats
  run_site deep_three   $BIN/colony_run $BAND $DEEP --no-deep-strips --days 12 --log-hours 24 --edge-stats --ring-stats --wall-stats
fi
if [[ ${1:-} != --deep-only ]]; then
  # The seven-tool schedule puts Alys on her way to dig a ledge
  # before anyone asks for the stone count on the first tick back.
  for mode in current shovel; do
    flags=()
    if [[ $mode == shovel ]]; then flags=(--no-sickles); fi
    run_site "straight_$mode" $BIN/colony_run $BAND $NORTH "${flags[@]}" --days 2 --log-hours 24 --wall-stats
    run_site "partial_$mode" $BIN/colony_run $BAND $NORTH "${flags[@]}" --days 2 --log-hours 24 --until-pile-wall --save "$TMP/half_$mode.castle"
  done
fi
if [[ -z ${1:-} ]]; then
  run_site north        $BIN/colony_run $BAND $NORTH --days 14 $STATS
  run_site north_off    $BIN/colony_run $BAND $NORTH --no-pile-walls --days 14 $STATS
  run_site north_norim  $BIN/colony_run $BAND $NORTH --no-pile-rim --days 14 $STATS
  run_site north_sheer  $BIN/colony_run $BAND $NORTH --no-wall-steps --days 14 $STATS
  run_site aslant       $BIN/colony_run $BAND $ASLANT --days 14 $STATS
  run_site aslant_off   $BIN/colony_run $BAND $ASLANT --no-pile-walls --days 14 $STATS
  run_site aslant_norim $BIN/colony_run $BAND $ASLANT --no-pile-rim --days 14 $STATS
  run_site aslant_sheer $BIN/colony_run $BAND $ASLANT --no-wall-steps --days 14 $STATS
  run_site hill         $BIN/colony_run $BAND $HILL --days 14 $STATS
  run_site hill_off     $BIN/colony_run $BAND $HILL --no-pile-walls --days 14 $STATS
  run_site walls_first  $BIN/colony_run $BAND $NORTH --later 0.25 pile-ground-now --later 0.25 pile-walls-now --days 14 $STATS
  run_site walls_sheer  $BIN/colony_run $BAND $NORTH --no-wall-steps --later 0.25 pile-ground-now --later 0.25 pile-walls-now --days 14 $STATS
  run_site paths_first  $BIN/colony_run $BAND $NORTH --later 0.25 paths-now --days 14 $STATS
  run_site nostone      $BIN/colony_run $NOSTONE --days 3 --log-hours 24 --who --wall-stats --edge-stats
  run_site nostone_off  $BIN/colony_run $NOSTONE --no-pile-walls --days 3 --log-hours 24 --who --wall-stats --edge-stats
  run_site wood         $BIN/colony_run $BAND $WOOD --days 12 --log-hours 24 --edge-stats --ring-stats --wall-stats --path-stats
  run_site wood_nodown  $BIN/colony_run $BAND $WOOD --no-line-down --days 12 --log-hours 24 --path-stats
fi
wait_sites

broken() { grep -c '^exit \|raised \|load failed' "$1"; }
living() { grep '^colony:' "$1" | tail -n 1 | grep -o '[0-9]* living'; }
num() { echo "$1" | sed -n "s/.*$2 *\([0-9][0-9]*\) $3.*/\1/p"; }
edge() { grep '^at the edge of a stockpile' "$1" | tail -n 1; }
walls_end() { grep '^walls at the end: stockpile' "$1" | tail -n 1; }
ring_end() { grep '^ring at the end: zone 2:' "$1" | tail -n 1; }
nowhere() { grep -c "can't get there" "$1"; }
# EDGE-LINE: over+under, bare, and stone+rock
sides() { echo $(( $(num "$1" "its own;" "with the land") + $(num "$1" "block over," "more than a block under") )); }
bare() { num "$1" "boards," "bare earth"; }
covered() { echo $(( $(num "$1" "of those" "laid stone") + $(num "$1" "laid stone," "rock or boards") )); }
# WALLS-LINE: blocks, laid, left
w_blocks() { num "$1" "m:" "blocks of stone"; }
w_laid() { num "$1" "stone," "laid"; }
w_left() { num "$1" "laid," "still to lay"; }
# RING-LINE: all laid as path, or a wall's top of stone in the strip kept for its walls (Set_Pile_Rim), but a few
# at its corners that are nobody's (four squarely, sixteen aslant, at the most); none still to lay
ring_all() {
  local n l t b w
  n=$(num "$1" "zone 2:" "block columns within"); l=$(num "$1" "its box:" "laid as path"); t=$(num "$1" "laid as path," "a path's still to lay")
  b=$(num "$1" "another zone's," "nobody's"); w=$(echo "$1" | sed -n -E "s/.*; and *([0-9]+) a wall.s top of stone in the strip.*/\1/p")
  [ -n "$n" ] && [ "$t" = 0 ] && [ "${b:-99}" -le 16 ] && [ $((l + ${w:-0} + b)) = "$n" ]
}
rim_end() { grep '^rim at the end: zone 2,' "$1" | tail -n 1; }
# RIM-LINE: its strip's columns that are a wall's, those of them stone to the top, a footpath over stone, earth showing
r_banked() { num "$1" "path's strip;" "with the land over its floor"; }
r_stone() { num "$1" "a wall's:" "stone to the top"; }
r_over() { num "$1" "stone to the top," "a path's footpath over the stone"; }
r_earth() { num "$1" "no earth in them," "earth showing"; }
# (of a stockpile put down without a strip, --no-pile-rim: the same of the columns squarely beside its ground)
o_over() { num "$1" "stone to the top," "a path's footpath over the stone"; }

# SHEER-LINE, STEPS-LINE (Set_Wall_Steps)
sheer_end() { grep '^sheer at the end: zone 2:' "$1" | tail -n 1; }
steps_end() { grep '^steps at the end: zone 2,' "$1" | tail -n 1; }
sh_n() { num "$1" "zone 2:" "block columns of stone at its edge"; }
st_walls() { num "$1" "rings:" "block columns of wall"; }
st_done() { num "$1" "lifts [0-9]*)," "of them with nothing more"; }
st_short() { num "$1" "dig or lay," "steeper than a ring a lift"; }
st_waits() { num "$1" "a ring a lift;" "waiting for their path"; }
st_beyond() { num "$1" "to be laid;" "beyond the wall"; }
st_laid() { num "$1" "none is wanted:" "laid as a path's ground"; }
st_off() { echo "$1" | sed -n -E "s/.*laid as a path.s ground \(([0-9]+) of them at another row.*/\1/p"; }
stepped() {  # LOG SHEERLOG: its walls stepped, none sheer; some sheer with --no-wall-steps
  local sh st so
  sh=$(sheer_end "$1"); st=$(steps_end "$1"); so=$(sheer_end "$2")
  [ "$(broken "$2")" = 0 ] && [ "$(sh_n "$sh")" = 0 ] && [ -n "$(st_walls "$st")" ] && [ "$(st_walls "$st")" -gt 0 ] \
    && [ "$(st_done "$st")" = "$(st_walls "$st")" ] && [ "$(st_short "$st")" = 0 ] && [ "$(st_waits "$st")" = 0 ] \
    && [ "$(st_laid "$st")" = "$(st_beyond "$st")" ] && [ "$(st_off "$st")" = 0 ] \
    && [ -n "$(sh_n "$so")" ] && [ "$(sh_n "$so")" -ge 1 ]
}

check_reload() {
  local mode=$1 part at left expected actual
  part=$(walls_end "$TMP/partial_$mode.log")
  at=$(awk '/^pile checkpoint:/ {print $3;exit}' "$TMP/partial_$mode.log")
  if [ -n "$at" ] && [ "$(broken "$TMP/partial_$mode.log")" = 0 ] && [ "$(w_laid "$part")" -gt 0 ] && [ "$(w_left "$part")" -gt 0 ]; then
    left=$(awk -v at="$at" 'BEGIN {printf "%.12f", 2 - at / 1440}')
    run_site "resumed_$mode" $BIN/colony_run --seed 1 --load "$TMP/half_$mode.castle" --days "$left" --log-hours 24 --wall-stats
    wait_sites
    expected=$(grep '^state: ' "$TMP/straight_$mode.log" | tail -n 1)
    actual=$(grep '^state: ' "$TMP/resumed_$mode.log" | tail -n 1)
    if [ "$(broken "$TMP/straight_$mode.log")" = 0 ] && [ "$(broken "$TMP/resumed_$mode.log")" = 0 ] && [ -n "$expected" ] && [ "$actual" = "$expected" ]; then
      echo "saved at $at s with $(w_laid "$part") of $(w_blocks "$part") blocks laid, loaded and run on to day two: the straight run's state"
    else
      echo "FAIL: east site saved at $at s, resumed '$actual', straight '$expected'"
      FAIL=1
    fi
  else
    echo "FAIL: the east site ($mode) never saved with a partial wall. Last count: $part"
    FAIL=1
  fi
}
if [[ ${1:-} != --deep-only ]]; then
  check_reload current
  check_reload shovel
fi
if [[ ${1:-} == --wall-only ]]; then
  rm -rf "$TMP"
  exit "$FAIL"
fi

# ---- h. a bank of four lifts: the awkward square at 1160 1090 turned, a stockpile on each side
# (Castle.Colony.Set_Deep_Strips, the night of 2026-12-13: a strip as wide as its wall has lifts, to four; and
# the ground between a path and a zone the path's to lay as far as such a strip is wide.  The stockpile on its
# south-east side, the third put down, zone 4: its own ground falls less than three metres, and the land beside
# it stands higher still.  It fails unless that stockpile keeps a strip of four rings with every block column of
# its wall having nothing more to dig or lay, none steeper than a ring a lift, none of stone sheer for more than
# a lift, **every block column of its strip beyond its wall laid as a path's ground and none left as the land
# lies** (64 were, with the verge reaching a metre as it did), every block of its wall laid, no side of any of
# the four stockpiles' ground earth, thirteen living; and unless with --no-deep-strips it keeps three rings,
# some of its wall is steeper (16 block columns) and some stone stands sheer (7).)
L="$TMP/deep.log"; O="$TMP/deep_three.log"; e=$(edge "$L")
# A worker used to stand 3.02–3.19 m from the outside corner and
# bring the whole tray back. Each coordinate is rounded to 0.01 m,
# so the printed distance can be up to sqrt(2) cm too long.
awk '
  /^hands:/ && $5 == "LAY_STONE" {
    d = sqrt(($8 - $12)^2 + ($9 - $13)^2)
    if (d > longest) {longest = d; witness = $0}
    n++
  }
  END {
    if (!n || longest > 3.015) {
      print "FAIL: missing or out-of-reach wall work", witness
      exit 1
    }
    printf "Stone laying sampled %d times, farthest block %.3f m from the worker.\n", n, longest
  }' "$L" || FAIL=1
st=$(grep '^steps at the end: zone 4,' "$L" | tail -n 1); sh=$(grep '^sheer at the end: zone 4:' "$L" | tail -n 1)
sto=$(grep '^steps at the end: zone 4,' "$O" | tail -n 1); sho=$(grep '^sheer at the end: zone 4:' "$O" | tail -n 1)
w=$(grep '^walls at the end: stockpile 4,' "$L" | tail -n 1)
land=$(echo "$st" | sed -n -E 's/.*, ([0-9]+) left as the land lies.*/\1/p')
rings=$(echo "$st" | sed -n -E 's/.*in a strip of ([0-9]+) rings.*/\1/p'); ringso=$(echo "$sto" | sed -n -E 's/.*in a strip of ([0-9]+) rings.*/\1/p')
if [ "$(broken "$L")" = 0 ] && [ "$(broken "$O")" = 0 ] && [ "$(grep -c '^stockpile put down' "$L")" = 4 ] && [ "$(living "$L")" = "13 living" ] \
   && [ "$rings" = 4 ] && [ -n "$(st_walls "$st")" ] && [ "$(st_walls "$st")" -gt 0 ] && [ "$(st_done "$st")" = "$(st_walls "$st")" ] \
   && [ "$(st_short "$st")" = 0 ] && [ "$(st_waits "$st")" = 0 ] && [ "$(st_laid "$st")" = "$(st_beyond "$st")" ] && [ "$land" = 0 ] \
   && [ "$(num "$sh" "zone 4:" "block columns of stone at its edge")" = 0 ] && [ -n "$(w_blocks "$w")" ] && [ "$(w_left "$w")" = 0 ] \
   && [ -n "$(sides "$e")" ] && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] \
   && [ "$ringso" = 3 ] && [ -n "$(st_short "$sto")" ] && [ "$(st_short "$sto")" -ge 1 ] \
   && [ -n "$(num "$sho" "zone 4:" "block columns of stone at its edge")" ] && [ "$(num "$sho" "zone 4:" "block columns of stone at its edge")" -ge 1 ]; then
  echo "a bank of four lifts (the awkward square at 1160 1090 turned, its third stockpile): a strip of $rings rings, $(st_walls "$st") block columns of wall each with nothing more to dig or lay, none steeper than a ring a lift, no stone sheer for more than a lift; $(st_beyond "$st") block columns of its strip beyond its wall, every one laid as a path's ground and none left as the land lies; all $(w_blocks "$w") blocks of its wall laid; none of the four stockpiles' $(sides "$e") sides earth; thirteen living; with --no-deep-strips a strip of $ringso rings, $(st_short "$sto") block columns of its wall steeper than a ring a lift and $(num "$sho" "zone 4:" "block columns of stone at its edge") of stone sheer"
else
  echo "FAIL: a bank of four lifts: $(grep -c '^stockpile put down' "$L") put down (4), $(living "$L"); steps: ${st:-no line}; sheer: ${sh:-no line}; walls: ${w:-no line}; edge: ${e:-none}; with --no-deep-strips: ${sto:-no line}; ${sho:-no line}"
  FAIL=1
fi

if [[ ${1:-} == --deep-only ]]; then
  rm -rf "$TMP"
  exit "$FAIL"
fi

# ---- a., b.: the site, the rule off beside it
site() {  # NAME LOG OFFLOG NORIMLOG SHEERLOG
  local name=$1 L=$2 O=$3 N=$4 S=$5 e o w r fl box yard m mn
  e=$(edge "$L"); o=$(edge "$O"); w=$(walls_end "$L"); r=$(ring_end "$L"); m=$(rim_end "$L"); mn=$(rim_end "$N")
  fl=$(grep "by the rule's own reading" "$L" | tail -n 1)
  box=$(grep '^box at the end: zone 2,' "$L" | tail -n 1 | grep -o '([0-9]* closed)')
  yard=$(grep '^yard at the end: zone 2,' "$L" | tail -n 1 | grep -o '9 places kept clear for it ( 9 of them closed)')
  if [ "$(broken "$L")" = 0 ] && [ "$(broken "$O")" = 0 ] && [ "$(living "$L")" = "13 living" ] \
     && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] && [ "$(covered "$e")" = "$(sides "$e")" ] \
     && [ -n "$(w_blocks "$w")" ] && [ "$(w_blocks "$w")" -gt 0 ] && [ "$(w_left "$w")" = 0 ] && ring_all "$r" \
     && echo "$fl" | grep -q ' 0 to move still, 0 waiting for a tree to be felled, 0 for the cart to go; left for good: 0 with something laid or built on top, 0 with water in them, 0 beside water, 0 with something standing over them, 0 too far off, 0 with no ground found' \
     && [ "$box" = "(9 closed)" ] && [ -n "$yard" ] && [ "$(nowhere "$L")" -le "$(nowhere "$O")" ] \
     && [ "$(sides "$o")" -gt 0 ] && [ $((2 * $(bare "$o"))) -gt "$(sides "$o")" ] \
     && [ -n "$(r_banked "$m")" ] && [ "$(r_banked "$m")" -gt 0 ] && [ "$(r_over "$m")" = 0 ] && [ "$(r_earth "$m")" = 0 ] \
     && [ "$(broken "$N")" = 0 ] && [ -n "$(o_over "$mn")" ] && [ "$(o_over "$mn")" -gt 0 ] \
     && stepped "$L" "$S"; then
    echo "$name, its walls stepped: $(st_walls "$(steps_end "$L")") block columns of wall, each with nothing more to dig or lay, none steeper than a ring a lift; no stone at its edge sheer for more than a lift (with --no-wall-steps $(sh_n "$(sheer_end "$S")") block columns$(sheer_end "$S" | sed -n 's/.*\( (the most [0-9]* blocks\)[,)].*/\1)/p')); $(st_beyond "$(steps_end "$L")") block columns beyond the wall or where none is wanted, every one laid as a path's ground, $(st_off "$(steps_end "$L")") of them off the row of the ground beyond it"
    echo "$name: $(sides "$e") sides of its ground with the land beside more than a block over or under, none of them earth at the end ($(num "$e" "of those" "laid stone") laid stone, $(num "$e" "laid stone," "rock or boards") stone and rock); of the strip it keeps for its walls $(r_banked "$m") block columns stand over its floor, $(r_stone "$m") of them stone to the top and the rest stone and rock, none a footpath over stone (with --no-pile-rim $(o_over "$mn") of the columns beside its ground are); all $(w_blocks "$w") blocks of its walls laid; its pathway laid as path beyond them ($(num "$r" "its box:" "laid as path") of $(num "$r" "zone 2:" "block columns within") block columns, the rest its walls' tops and a few at its corners); nothing to move, nothing left for good; only the campfire's nine places closed; thirteen living; $(nowhere "$L") lines of \"can't get there\" ($(nowhere "$O") with --no-pile-walls); with --no-pile-walls $(bare "$o") of its $(sides "$o") such sides bare earth"
  else
    echo "FAIL: $name: $(broken "$L")/$(broken "$O")/$(broken "$N")/$(broken "$S") broken, $(living "$L"); steps: $(steps_end "$L"); sheer: $(sheer_end "$L"); with --no-wall-steps: $(sheer_end "$S"); edge: ${e:-none}; walls: ${w:-none}; ring: ${r:-none}; rim: ${m:-none} (some a wall's, none a footpath over stone, none earth); with --no-pile-rim: ${mn:-none} (some a footpath over stone); flat: ${fl:-none}; closed ${box:-?}, yard ${yard:-?}; can't get there $(nowhere "$L") for $(nowhere "$O"); off: ${o:-none}"
    FAIL=1
  fi
}
site "east of the square" "$TMP/north.log" "$TMP/north_off.log" "$TMP/north_norim.log" "$TMP/north_sheer.log"
site "at 45 degrees" "$TMP/aslant.log" "$TMP/aslant_off.log" "$TMP/aslant_norim.log" "$TMP/aslant_sheer.log"

# ---- c. his hillside: cut fifteen, walled to its top
cut=$(grep 'stockpile \(to be \)\?made one level' "$TMP/hill.log" | head -n 1 | sed -n 's/.*the deepest cut \([0-9]*\) blocks.*/\1/p')    # (its line as it is put down: the band's to make, Set_Pile_Labour)
e=$(edge "$TMP/hill.log"); o=$(edge "$TMP/hill_off.log"); w=$(walls_end "$TMP/hill.log")
ohigh=$(echo "$o" | sed -n 's/.*the highest \([0-9]*\) blocks.*/\1/p')
m=$(rim_end "$TMP/hill.log")
if [ "$(broken "$TMP/hill.log")" = 0 ] && [ -n "$cut" ] && [ "$cut" -ge 15 ] && [ -n "$ohigh" ] && [ "$ohigh" -ge 15 ] && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] \
   && [ -n "$(w_blocks "$w")" ] && [ "$(w_left "$w")" = 0 ] && [ "$(living "$TMP/hill.log")" = "13 living" ] \
   && [ -n "$(r_banked "$m")" ] && [ "$(r_banked "$m")" -gt 0 ] && [ "$(r_over "$m")" = 0 ] && [ "$(r_earth "$m")" = 0 ]; then
  echo "his hillside with its pathway (tools/played_before.sh's options less --no-pile-ring and --no-pile-flat): cut $cut blocks; with --no-pile-walls the highest bare bank $ohigh blocks ($(bare "$o") of $(sides "$o") sides bare); with the rule none of its $(sides "$e") sides earth, all $(w_blocks "$w") blocks of its walls laid, of its strip $(r_banked "$m") block columns a wall's and none a footpath over stone; thirteen living ($(ring_end "$TMP/hill.log" | sed 's/^ring at the end: zone 2: //'))"
else
  echo "FAIL: his hillside: cut ${cut:-?} (15 or more), the highest bare bank without ${ohigh:-?} (15 or more); edge: ${e:-none}; walls: ${w:-none}; rim: ${m:-none}; $(living "$TMP/hill.log")"
  FAIL=1
fi

# ---- d. the two orders
order() {  # NAME LOG RING-AFTER WALLS-AFTER (what the order is to leave: the pathway's laid count, the walls' laid count)
  local name=$1 L=$2 ra wa e w r
  # (after the last of its orders: the walls' arm gives two, its ground made level first)
  ra=$(grep '^ring after that order: zone 2:' "$L" | tail -n 1); wa=$(grep '^walls after that order: stockpile' "$L" | tail -n 1)
  e=$(edge "$L"); w=$(walls_end "$L"); r=$(ring_end "$L")
  if [ "$(broken "$L")" = 0 ] && [ "$(num "$ra" "its box:" "laid as path")" = "$3" ] && [ "$(w_laid "$wa")" = "$4" ] \
     && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] && [ "$(w_left "$w")" = 0 ] && ring_all "$r" \
     && [ "$(living "$L")" = "13 living" ]; then
    echo "$name: after the order its pathway $(num "$ra" "its box:" "laid as path") block columns laid as path, its walls $(w_laid "$wa") of $(w_blocks "$wa") blocks laid; at the end none of its $(sides "$e") sides earth, all $(w_blocks "$w") blocks of its walls laid, its pathway laid as path"
  else
    echo "FAIL: $name: after the order ${ra:-no ring line} / ${wa:-no walls line}; at the end edge ${e:-none}, walls ${w:-none}, ring ${r:-none}; $(living "$L")"
    FAIL=1
  fi
}
# (a stepped wall waits for its path: by the order nothing of it is wanted and nothing laid; and as on the morning of
# 2026-12-12, --no-wall-steps, the order lays its walls)
wf=$(grep '^walls after that order: stockpile' "$TMP/walls_first.log" | tail -n 1)
if [ -z "$wf" ] || [ "$(w_blocks "$wf")" != 0 ] || [ "$(w_laid "$wf")" != 0 ]; then
  echo "FAIL: its walls ordered laid before any metre of its pathway: a stepped wall waits for its path, and after the orders '${wf:-no walls line}' (no block wanted, none laid)"
  FAIL=1
fi
order "its ground made level and its walls ordered laid before any metre of its pathway (a stepped wall waits for its path: none laid by the order)" "$TMP/walls_first.log" 0 0
ws=$(grep '^walls after that order: stockpile' "$TMP/walls_sheer.log" | tail -n 1)
if [ -z "$(w_blocks "$ws")" ] || [ "$(w_blocks "$ws")" = 0 ]; then
  echo "FAIL: with --no-wall-steps, its walls laid before any metre of its pathway: no block of wall was wanted after its orders ('${ws:-no walls line}'): its ground was not made level by the first of them"
  FAIL=1
fi
order "with --no-wall-steps, its ground made level and its walls laid before any metre of its pathway" "$TMP/walls_sheer.log" 0 "$(w_blocks "$ws")"
# The bare pathway here has 1080 columns. The finished wall takes 17
# of them for the tread at a two-block bank (Rim_Plan_Of). Check both
# states and require the same final path, stone and corners in either order.
order "its pathway laid before any of its ground is made or any block of its walls laid" "$TMP/paths_first.log" 1080 0
if [ "$(ring_end "$TMP/paths_first.log")" != "$(ring_end "$TMP/north.log")" ]; then
  echo "FAIL: path first and ordinary construction leave different surfaces in the ring"
  FAIL=1
fi

# ---- e. no stone to be had
w=$(walls_end "$TMP/nostone.log"); m=$(grep '^walls at the end: the band laid' "$TMP/nostone.log")
mo=$(grep '^walls at the end: the band laid' "$TMP/nostone_off.log")
look=$(echo "$m" | sed -n 's/.*looking for work \([0-9]*\),.*/\1/p'); look_off=$(echo "$mo" | sed -n 's/.*looking for work \([0-9]*\),.*/\1/p')
none=$(echo "$m" | sed -n 's/.*found nothing of them it could do \([0-9]*\) times.*/\1/p')
most=$((13 * (72 - 31)))   # (thirteen members, from the thirty-first hour, when it is put down, to the seventy-second)
if [ "$(broken "$TMP/nostone.log")" = 0 ] && [ "$(broken "$TMP/nostone_off.log")" = 0 ] && [ -n "$(w_blocks "$w")" ] \
   && [ $((2 * $(w_left "$w"))) -gt "$(w_blocks "$w")" ] && [ "$(living "$TMP/nostone.log")" = "13 living" ] \
   && [ "$(living "$TMP/nostone_off.log")" = "13 living" ] && [ -n "$look" ] && [ -n "$look_off" ] \
   && [ $((10 * look)) -le $((11 * look_off)) ] && [ -n "$none" ] && [ "$none" -le "$most" ]; then
  echo "no stone to be had (no porters, stone cut off at the thirtieth hour, the stockpile put down at the thirty-first): its walls wanted to the end, $(w_left "$w") of $(w_blocks "$w") blocks left unlaid ($(w_laid "$w") laid); the band looking for work $look member-minutes, $look_off with --no-pile-walls; one found nothing of them it could do $none times, no more than one a member an hour ($most); thirteen living ($(echo "$m" | sed 's/^walls at the end: //'))"
else
  echo "FAIL: no stone to be had: walls ${w:-none}; ${m:-no measures}; looking for work ${look:-?} for ${look_off:-?}; found nothing ${none:-?} times (no more than $most); $(living "$TMP/nostone.log"), $(living "$TMP/nostone_off.log")"
  FAIL=1
fi

# ---- g. in the wood: four stockpiles round a square among trees
L="$TMP/wood.log"; e=$(edge "$L")
pall=$(grep '^path-stats at the end: ALL' "$L"); pnod=$(grep '^path-stats at the end: ALL' "$TMP/wood_nodown.log")
nog=$(num "$pall" "built," "no ground in the window"); nog_off=$(num "$pnod" "built," "no ground in the window")
tolay=$(num "$pall" "footpath," "to lay")
bad=""
for z in 2 3 4 5; do
  st=$(grep "^steps at the end: zone $z," "$L" | tail -n 1); sh=$(grep "^sheer at the end: zone $z:" "$L" | tail -n 1)
  { [ -n "$st" ] && [ -n "$(st_walls "$st")" ] && [ "$(st_walls "$st")" -gt 0 ] && [ "$(st_done "$st")" = "$(st_walls "$st")" ] \
    && [ "$(st_waits "$st")" = 0 ] && [ "$(num "$sh" "zone $z:" "block columns of stone at its edge")" = 0 ]; } || bad="$bad zone $z (${st:-no steps line}; ${sh:-no sheer line})"
done
left=$(grep '^walls at the end: stockpile' "$L" | grep -vc ' 0 still to lay')
if [ "$(broken "$L")" = 0 ] && [ "$(broken "$TMP/wood_nodown.log")" = 0 ] && [ "$(grep -c '^stockpile put down' "$L")" = 4 ] \
   && [ "$(living "$L")" = "13 living" ] && [ -z "$bad" ] && [ "$(grep -c '^walls at the end: stockpile' "$L")" = 4 ] && [ "$left" = 0 ] \
   && [ -n "$(sides "$e")" ] && [ "$(sides "$e")" -gt 0 ] && [ "$(bare "$e")" = 0 ] \
   && [ "$nog" = 0 ] && [ "$tolay" = 0 ] && [ -n "$nog_off" ] && [ "$nog_off" -gt 0 ]; then
  echo "in the wood, four stockpiles round a square among trees: every stretch of path laid whole, no block column of them with no ground found (with --no-line-down $nog_off, under a bough); none of their $(sides "$e") sides more than a block off the land beside shows earth; every block column of their walls with nothing more to dig or lay, none waiting, no stone sheer for more than a lift, every block of their walls laid; $(living "$L")"
else
  echo "FAIL: in the wood: $(grep -c '^stockpile put down' "$L") put down (4), $(living "$L"); walls not right:${bad:- none}; $left stockpiles with blocks of wall still to lay; edge: ${e:-none}; paths: ${pall:-no line}; with --no-line-down: ${pnod:-no line}"
  FAIL=1
fi

rm -rf "$TMP"
exit "$FAIL"
