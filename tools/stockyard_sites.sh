#!/bin/bash
# A stockyard on rising ground must never leave its builder in a pit: the band
# of thirteen with housing, the stockpile and a stockyard on two sites of seed 1
# where one dug by rows from the path starved its builder (2026-11-18: beside a
# path aslant up the hillside east of the reference stake; and the largest
# stockyard, 25 m a side, on the same hillside), eighteen days each.  It fails
# if the storehouse does not stand by then or anyone has starved or died.
# And a third site since 2026-11-19, when paths came to be ordered straight or
# at 45 degrees: a stockyard beside a path at 45 degrees, on the flat south-west
# of the stake (one corner of its box at the path).  On the hillside no box of
# ten tried beside the 45-degree line is taken (the storehouse would stand more
# than 2 m off its path, or the ground falls too far): that site's slant is
# kept as it was found, with --no-path-snap.
# Since 2026-11-20 (his word: "go on with the second way for the stockyard") a
# stockyard beside a path at 45 degrees is laid out along the path, its
# storehouse drawn turned and walked where it is drawn: the third site is as
# it was with --no-yard-turn, and three more are laid out along their paths:
# on the flat; the least there is (15 m by 15 m) on ground that falls 3 m, with
# a stair to its way in; and the largest (25 m by 25 m).  Those three fail too
# if any block column of the yard's ground is off its level or grown over, if
# anyone stood in a wall as the storehouse is drawn, or if nobody was within
# it or walked where its blocks stand (colony_run --turn-stats).
# Since 2026-11-21 (his "For the stockyard, lets expand the zones to 20x20")
# the player's stockyard is put down whole, twenty metres square with its path
# (--stockyard-box X Y WAY): three more sites, each held along a path that is
# there: on the hillside (the storehouse takes thirteen days of the eighteen);
# along the path at 45 degrees on the flat; and along the one that falls,
# on its other side (on the side the least stockyard lies, no box of twenty
# metres is taken: its ground falls more than a storehouse's may).  Those
# fail too unless all four hundred places are taken and the storehouse fronts
# the stockyard's own path (colony_run --box-stats).
# Since the storehouse is 12 m by 8 m and stands a metre and a half from its
# path (his "8x12", the same day; 3.5 m beside a path at 45 degrees, where its
# own blocks would otherwise stand on the path): the first six sites, and the
# box on the hillside, keep the storehouse of before (--storehouse 10 5 4.5:
# they are tests of ground that the new one is refused on, its floor too far
# off its path's level for the three steps a metre and a half leaves; the two
# least stockyards along a path at 45 degrees are too small for it); the two
# boxes along the paths at 45 degrees have the new one, and two more sites
# with it: a box south of the west path, squarely, and the largest stockyard
# of two corners along the path at 45 degrees.  Every site fails now too
# unless the lord's cart is brought before the storehouse and its salt
# carried in (it was not, at four of the nine, until its place was looked
# for), and unless every block column the storehouse's own blocks stand in
# is its stockyard's ground.
# Each member's state is printed each hour (--who --log-hours 1; twice a day
# until 2026-11-21 noon, which an hour at nothing could fall between).
# Since the evening of 2026-11-21 (his "I was talking about the stockyard
# having the stair in the corner rather than the middle"): a stockyard whose
# way in across the staging would have steps has its way in at an end of its
# front instead, in a corner of the zone.  Every site fails now if a stair
# stands at the middle of its storehouse's front, if any spot on its ground
# or within 2 m of it can be got to from the fire and not back (a pit:
# colony_run --yard-pits), or if there is no way from the fire to the middle
# of the storehouse's floor and back.  The hillside sites of before (the
# storehouse of before, 4.5 m of staging) have the path level at one end of
# their front and over two metres off the floor at the other, or no path
# there: they have no stair now, and their way in is the level end.  Three
# more sites, each a square with a stockyard put down whole against a side
# where the storehouse of 12 m by 8 m had steps before it: seven steps down
# in the far corner from a level one (squarely, and along a path at 45
# degrees), and five steps up from a path under the floor; they fail unless
# the stair is as long as that and at an end of the front.
# Since 2026-11-22 (his "Set the floors level of the stockyard to the path
# level at the lower corner, the higher corner along the path gets the
# stairs", and "After 2m no stair built"): a levelled stockyard's floor lies
# at its path's level at the lower corner of its front, whatever the land
# does under the rest of it, and its stair stands at the higher corner.  The
# three sites with a stair have other stairs for it (the floor a block lower
# south of the square at 1238 1058: eight steps for seven; west of the one
# at 860 880 the floor is the lower corner's now, five blocks down, and the
# stair comes down three steps at the other corner where it went up five).
# Three more sites: the box on the hillside with the storehouse of 12 m by
# 8 m, which was refused until then (its floor at the path's level at the
# low corner, the other corner two and a half metres over it: no stair);
# east of a square at 820 960, refused until then too (five steps); and
# north of one at 840 820, its floor six blocks lower than the land chose,
# the far corner over two metres: no stair.  **At those three no place
# before the storehouse takes the lord's cart** (the staging is a metre and
# a half, its rim a wall where the path stands over it, and the cart's bed
# wants a block clear of anything higher on every side): it stays where it
# stood, the runner says so, and a site told --no-cart-place fails unless
# it does; every other site still fails unless the cart is brought before
# the storehouse and its salt carried in.
# (A layout of before, its stockpile stepped, --no-pile-flat, as the overhaul's rules are held off here: the
# one-level rule, on by default since 2026-12-11, is tools/pile_flat.sh's.)
# Since the evening of 2026-12-14 (Castle.Colony.Set_Yard_Rim, --no-yard-rim; rule 3 of the rule set, his "the
# retaining wall is stepped like the sqaure, it is the rule for ALL retaining walls"): a stockyard put down
# whole keeps a strip for its walls, as many rings as its banks have lifts, to four, and its storehouse's
# builders step them in it.  Each of the ten put down whole fails now unless it keeps a strip, every block
# column of the wall planned in it has nothing more to dig or lay at the end, none stands steeper than a
# ring a lift, none waits for its path, no side of the yard's own edge with the land beside more than a block
# over or under shows earth (colony_run --edge-stats), and **no block column of laid stone on it or by it
# stands more than a lift, a metre, over one squarely beside it but a step of its own stair** (--sheer-stats:
# none of 2,853 at the ten but nine steps of two corner stairs, whose inner side stands over the yard's floor
# beside the flight as it did; 718 of 1,818 stood so without the rule, up to four metres, which the site
# kept with --no-yard-rim, below, must still find).  The six zoned between two corners keep no strip (the
# scripts' way of zoning one; the player's with Set_Yard_Box off) and are held as before.
# **One site is refused with the rule and kept without it**: north of the square at 840 820 the stockyard's
# bank asks four rings, its box lies a metre further up the slope, and its ground then falls more than his
# three metres from end to end ("its ground will not take the storehouse: it falls more than 3 m from end to
# end").  It was the test of a floor six blocks under the land's own choice with no stair: it runs on with
# --no-yard-rim, as it was, and fails unless stone stands sheer there; and the same put-down with the rule
# fails unless it is refused in those words.  (Of 1,124 places a stockyard was held at round ten stakes,
# colony_run --square-scan 100 20 --yard-census, 762 take one with the rule for 767 without.)
# And the box on the hillside, whose strip is three rings and 374 block columns of wall, is saved with that
# wall part made at a rebuild, then run on to its twelfth day. Daily samples can miss the entire
# construction of the wall. Compare with the straight run's state. (Not west of the square at
# 860 880, with the most wall: a save of that layout parts from its straight run with the rule off too,
# e929b20fe3c06c55 against 21b132fce7170c4c from its fourth day to its twelfth; State.md, "Found and not
# mended", has the kind: a stretch of path looked at again after a load.)
# **Since the night of 2026-12-14 two more, at 45 degrees with a bank of two lifts and more** (a square of the
# size of the day with every rule as it is, the stockyard held along its path): north-east of the square at
# 1146 1106, a bank of three lifts, a strip of three rings and 513 block columns of wall; and in the wood by
# the square at 880 920, four lifts, four rings, 832 block columns, three trees standing where its wall is to
# stand as it is put down (read from the same run a day and a half in: it fails unless some stand there then
# and none at the end).  Each fails as the others put down whole do, and unless its strip is two rings or
# more.  They are what the earlier sites never had: **a stockyard aslant whose wall has ledges**.  The walking
# map's cells lie square to the grid, a ledge of a wall aslant that is a row of block columns wider than two
# has cells a cell away from the next level down, and such a cell is dropped onto from the ledge above and not
# left (the spec, Set_Wall_Shut): at the first of the two, eleven spots along its north-east side, where the
# yard's own ground beyond its site's design widens the first ledge.  With the rule nobody stands on such a
# wall once the storehouse's ground is made; **the same site with --no-wall-shut fails unless a spot that
# cannot be got back from is found** (11).  And where three builders stood starving from the sixth day in a
# pocket at that yard's north corner, its own ground beyond the site's design made level with the floor, the
# storehouse never raised: found on a first cut of this rule, and what that ground being the wall's first
# ledge is for; the site fails on anyone starving as every site does.
# That site is saved with its ground made, its strip shut and its storehouse's frame part raised (the first of
# its fourth, fifth and sixth days at which the save's own lines say so) and run on to its twelfth day: the
# straight run's state.
#   tools/stockyard_sites.sh      (some eight minutes, release; exits 1 on a failure)
#   tools/stockyard_sites.sh --wall-only  (hillside reload alone)
#   BIN=dir   another build's bin directory
#   KEEP=dir  each site's log is kept there
#   EXTRA="options"   more colony_run options for every site
# Since 2026-11-27 (a zone's ground made at its path's height; colony_run --level-stats) each line
# says how the floor stands against its path as laid where that is highest, and a site fails if
# its storehouse or a hovel of its band's was left under its path where the rule would have raised
# it.  **No site here has one**: at eight the path is level along the front and the floor is at
# its row, at nine it climbs three to eleven rows and his word of 2026-11-22 stands, so with
# the rule off (its option given in EXTRA) every log is the same and this script does not fail for want of the rule
# (tools/turned_streets.sh and tools/level_sites.sh do; the stockyard's own clause is held by
# colony_check's made-up path alone).
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
TMP=${KEEP:-$(mktemp -d)}; mkdir -p "$TMP"; rm -f "$TMP/failed"
FAIL=0
BAND="--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --camp 1172 1082 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --path 1176 1076 1140 1076 --housing 1141 1077 1167 1087 --housing 1141 1075 1175 1065 --stockpile 1180 1075 1190 1065 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
# (the same band without the housing south of the west path, which the third site's path runs through)
BAND_SW="--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --camp 1172 1082 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --path 1176 1076 1140 1076 --housing 1141 1077 1167 1087 --stockpile 1180 1075 1190 1065 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
# (a band of thirteen with no stake of its own: for a site that founds its colony on a square)
BAND_SQ="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --no-paths-beside --no-pile-ring --no-cart-roads --square-11 --no-pile-flat"
# (the same band on a square of the size of the day, every rule as it is: the sites of 2026-12-14's night)
BAND_NOW="--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1"
check_hillside_wall() {
  local straight SAVED l SW SN left A B
  # ---- saved with its strip's wall part made, and run on (the box on the hillside: three rings)
  local HILL="--path 1194 1076 1224 1076 --stockyard-box 1209 1065.5 4 --storehouse 10 5 4.5"
  # A whole wall can go up in less than a day. Probe at rebuilds in one
  # run and save on the first partial wall, then play out the same 12 days.
  if echo " $EXTRA " | grep -q -- ' --no-yard-rim '; then
    echo "saved with its strip's wall part made: no strip (--no-yard-rim given)"
  else
    $BIN/colony_run $BAND $HILL $EXTRA --days 12 --log-hours 24 > "$TMP/hill_straight.log" 2>&1 &
    straight=$!
    $BIN/colony_run $BAND $HILL $EXTRA --days 12 --log-hours 24 --until-yard-wall --save "$TMP/hill.castle" > "$TMP/hill_save.log" 2>&1 || FAIL=1
    wait "$straight" || FAIL=1
    SAVED=$(awk '/^yard checkpoint:/ {print $3; exit}' "$TMP/hill_save.log")
    l=$(grep '^steps at the end (the stockyard)' "$TMP/hill_save.log")
    SW=$(echo "$l" | sed -n 's/.* rings: *\([0-9]*\) block columns of wall.*/\1/p')
    SN=$(echo "$l" | sed -n 's/.*), *\([0-9]*\) of them with nothing more to dig or lay.*/\1/p')
    if [ -n "$SAVED" ] && [ "${SN:-0}" -gt 0 ] && [ "$SN" -lt "${SW:-0}" ]; then
      left=$(awk -v at="$SAVED" 'BEGIN {printf "%.12f", 12 - at / 1440}')
      $BIN/colony_run --seed 1 --load "$TMP/hill.castle" $EXTRA --days "$left" --log-hours 24 > "$TMP/hill_on.log" 2>&1 || FAIL=1
      A=$(grep '^state:' "$TMP/hill_straight.log" | tail -n 1)
      B=$(grep '^state:' "$TMP/hill_on.log" | tail -n 1)
      if [ -n "$A" ] && [ "$A" = "$B" ]; then
        echo "the box on the hillside, saved at $SAVED s with $SN of its strip's $SW block columns of wall made, loaded and run on to its twelfth day: the straight run's state"
      else
        echo "FAIL: hillside saved at $SAVED s with $SN of $SW wall columns made, resumed '$B', straight '$A'"
        FAIL=1
      fi
    else
      echo "FAIL: the box on the hillside never saved with a partial wall. Last count: $l"
      FAIL=1
    fi
  fi
}
if [ "${1:-}" = --wall-only ]; then
  check_hillside_wall
  [ -z "$KEEP" ] && rm -rf "$TMP"
  exit "$FAIL"
fi

site() {  # NAME OPTIONS...
  local name=$1; shift
  local band=$BAND
  if [ "$1" = "--band-sw" ]; then band=$BAND_SW; shift; fi
  if [ "$1" = "--band-sq" ]; then band=$BAND_SQ; shift; fi
  if [ "$1" = "--band-now" ]; then band=$BAND_NOW; shift; fi
  local minrings=1                     # (--rings N: its strip is to be N rings wide or more)
  if [ "$1" = "--rings" ]; then minrings=$2; shift 2; fi
  local steps="" rise=""
  local profile=()
  # Swept count, original count and height from the yard to the path.
  if [ "$1" = "--steps" ]; then
    steps=$2
    if [[ " $EXTRA " == *" --no-wall-joins "* ]]; then steps=$3; profile=(--straight); fi
    rise=$4
    shift 4
    set -- "$@" --yard-map
  fi
  local nocart=0                       # (--no-cart-place: no place before its storehouse takes the lord's cart, and it says so)
  if [ "$1" = "--no-cart-place" ]; then nocart=1; shift; fi
  local along=0 box=0 walls="40 by 20"
  if [ "$1" = "--along" ]; then along=1; shift; fi
  if [ "$1" = "--box" ]; then box=1; shift; fi
  if [ "$1" = "--new" ]; then walls="48 by 32"; shift; else set -- "$@" --storehouse 10 5 4.5; fi
  local norim=0                        # (--no-rim: put down against its path and walled on its own rim, as before 2026-12-14)
  if [ "$1" = "--no-rim" ]; then norim=1; shift; set -- "$@" --no-yard-rim; fi
  $BIN/colony_run $band "$@" $EXTRA --days 18 --log-hours 1 --who --turn-stats --box-stats --level-stats --yard-walls --yard-pits --sheer-stats --ring-stats --edge-stats > "$TMP/$name.log" 2>&1
  local starving living standing
  starving=$(grep -c 'starving\|has died of hunger' "$TMP/$name.log")
  local empty        # (member-hours with an empty belly: counted and said, not failed on)
  empty=$(grep -c '^  who: [A-Za-z]*, *-\{0,1\}0 % fed: .*(at [-0-9.]* [-0-9.]* [-0-9.]*)$' "$TMP/$name.log")
  living=$(grep '^colony:' "$TMP/$name.log" | tail -n 1 | grep -o '[0-9]* living')
  standing=$(grep -c 'storehouse: on the stockyard, standing' "$TMP/$name.log")
  # (laid out along its path: its ground, and who walked where)
  local turned line off grown within blocks wall
  line=$(grep '^  the storehouse, drawn turned' "$TMP/$name.log")
  turned=$(echo "$line" | grep -c 'STANDING')
  off=$(echo "$line" | sed -n 's/.* \([0-9]*\) not at their level.*/\1/p')
  grown=$(echo "$line" | sed -n 's/.* \([0-9]*\) with something growing over.*/\1/p')
  within=$(echo "$line" | sed -n 's/.*within it \([0-9]*\),.*/\1/p')
  blocks=$(echo "$line" | sed -n 's/.*where its blocks stand \([0-9]*\),.*/\1/p')
  wall=$(echo "$line" | sed -n 's/.*in a wall as drawn \([0-9]*\);.*/\1/p')
  # (put down whole: all of its places, and its storehouse before its own path)
  local whole fronts
  whole=$(grep -c 'stockyard put down: 400 places' "$TMP/$name.log")
  fronts=$(grep -c '^storehouse at the end: .*it fronts its stockyard.s own path' "$TMP/$name.log")
  # (its walls as asked, its own blocks all on its own ground; the cart before it, its salt inside)
  local size own cart salt
  size=$(grep -c "^storehouse at the end: walls $walls blocks" "$TMP/$name.log")
  own=$(grep '^storehouse at the end' "$TMP/$name.log" | sed -n 's/.*; \([0-9]*\) block columns its own blocks stand in are not.*/\1/p')
  cart=$(grep -c '^cart at the end: .*before the storehouse' "$TMP/$name.log")
  local noplace                        # (no place before the storehouse takes it: it stays where it is, said and not failed)
  noplace=$(grep -c "^cart at the end: .*no place by its storehouse's front takes it" "$TMP/$name.log")
  salt=$(grep '^salt' "$TMP/$name.log" | tail -n 1 | sed -n 's/^salt: \([0-9]*\) lb in the cart.*/\1/p')
  # (where its way in is, its stair, pits on its ground, the way from the fire into the storehouse)
  local stone way cols pits inout wayword
  stone=$(grep "^stockyard's stone at the end" "$TMP/$name.log")
  way=$(echo "$stone" | sed -n "s/.*its way in at \(the middle of the storehouse's front\|its front's low end\|its front's high end\),.*/\1/p")
  cols=$(echo "$stone" | sed -n 's/.*of *\([0-9]*\) columns of steps.*/\1/p')
  pits=$(grep '^yard pits: of' "$TMP/$name.log" | sed -n 's/.*from the fire, *\([0-9]*\) cannot be got back from.*/\1/p')
  inout=$(grep '^yard pits: of' "$TMP/$name.log" | grep -c 'no way')
  local unraised lvl                   # (floors the rule of a zone's level would have raised and did not; its floor against its path)
  unraised=$(grep '^  level: ' "$TMP/$name.log" | grep -c 'would raise')
  lvl=$(grep '^  level: storehouse' "$TMP/$name.log" | sed -n 's/.*; \(\(UNDER\|over\|level with\) its path where that is highest[^;]*\);.*/\1/p')
  # (the strip it keeps for its walls, Set_Yard_Rim: its rings, the block columns of wall planned in it, those with
  # nothing more to dig or lay, those steeper than a ring a lift, those waiting for a path; laid stone on it or by
  # it that stands more than a lift over a column beside it, and how many of those are a step of its stair; sides
  # of its own edge that show earth)
  local stepl rings wcols wdone wshort wwait sline stone sheer stair bare stripword trees
  stepl=$(grep '^steps at the end (the stockyard)' "$TMP/$name.log")
  trees=$(echo "$stepl" | sed -n 's/.*; *\([0-9]*\) trees standing where its wall is to stand.*/\1/p')
  rings=$(echo "$stepl" | sed -n 's/.*its walls stepped in a strip of *\([0-9]*\) rings.*/\1/p')
  wcols=$(echo "$stepl" | sed -n 's/.* rings: *\([0-9]*\) block columns of wall.*/\1/p')
  wdone=$(echo "$stepl" | sed -n 's/.*), *\([0-9]*\) of them with nothing more to dig or lay.*/\1/p')
  wshort=$(echo "$stepl" | sed -n 's/.*dig or lay, *\([0-9]*\) steeper than a ring a lift.*/\1/p')
  wwait=$(echo "$stepl" | sed -n 's/.*a ring a lift; *\([0-9]*\) waiting for their path.*/\1/p')
  sline=$(grep '^stone sheer at the end: zone .*(the stockyard)' "$TMP/$name.log")
  stone=$(echo "$sline" | sed -n 's/.*(the stockyard): *\([0-9]*\) block columns topped.*/\1/p')
  sheer=$(echo "$sline" | sed -n 's/.*on it or by it; *\([0-9]*\) of them stand.*/\1/p')
  stair=$(echo "$sline" | sed -n 's/.*; *\([0-9]*\) of the sheer a step of a stair.*/\1/p')
  bare=$(grep '^at the edge of the stockyard' "$TMP/$name.log" | sed -n 's/.* \([0-9]*\) bare earth.*/\1/p')
  stripword=""
  if [ $box = 1 ] && [ $norim = 0 ]; then
    stripword="; a strip of ${rings:-no} rings, ${wcols:-?} block columns of wall in it all made, ${sheer:-?} of ${stone:-?} block columns of stone sheer (${stair:-0} a step of its stair)"
  elif [ $norim = 1 ]; then
    stripword="; walled on its own rim (--no-yard-rim), ${sheer:-?} of ${stone:-?} block columns of stone sheer"
  fi
  wayword="its way in at $way, $( [ "${cols:-0}" = 0 ] && echo "no stair" || echo "$cols block columns of steps" ), no pit$( [ "$noplace" = 1 ] && echo "; no place before the storehouse takes the lord's cart" ); its floor ${lvl:-not read against its path}"
  if [ -z "$way" ] || [ -z "$cols" ] || [ "${pits:-9}" != 0 ] || [ "$inout" != 0 ]; then
    echo "FAIL: $name: its way in '${way:-not said}', ${cols:-?} block columns of steps; ${pits:-?} spots on its ground or by it that can be got to from the fire and not back; $(grep '^yard pits: of' "$TMP/$name.log" | sed 's/.*; from the fire/from the fire/')"
    touch "$TMP/failed"
  elif [ "$way" = "the middle of the storehouse's front" ] && [ "$cols" != 0 ]; then
    echo "FAIL: $name: a stair of $cols block columns stands at the middle of its storehouse's front (a stockyard's stair stands in a corner of the zone)"
    touch "$TMP/failed"
  elif [ -n "$steps" ] && { [ "$cols" != "$steps" ] || [ "$way" = "the middle of the storehouse's front" ]; }; then
    echo "FAIL: $name: its stair has $cols block columns of steps at $way ($steps wanted, at an end of its front)"
    touch "$TMP/failed"
  elif [ -n "$steps" ] && ! python3 tools/yard_stairs.py "$TMP/$name.log" "$steps" "$rise" "${profile[@]}"; then
    echo "FAIL: $name: the stair does not give a continuous climb to the path"
    touch "$TMP/failed"
  elif [ "$unraised" != 0 ]; then
    echo "FAIL: $name: $unraised floors left under their path that the rule of a zone's level would raise: $(grep '^  level: ' "$TMP/$name.log" | grep 'would raise' | cut -c1-90 | tr '\n' ' ')"
    touch "$TMP/failed"
  elif [ "$starving" != 0 ] || [ "$living" != "13 living" ] || [ "$standing" -le 0 ]; then
    echo "FAIL: $name: $starving lines of someone starving, $living, storehouse standing in $standing lines"
    touch "$TMP/failed"            # (each site runs in a shell of its own)
  elif [ $box = 1 ] && [ $norim = 0 ] && { [ -z "$rings" ] || [ "${rings:-0}" -lt $minrings ] || [ "${wcols:-x}" != "${wdone:-y}" ] || [ "${wshort:-9}" != 0 ] || [ "${wwait:-9}" != 0 ] || [ "${bare:-9}" != 0 ] || [ -z "$sheer" ] || [ $((${sheer:-9} - ${stair:-0})) != 0 ] || [ "${trees:-9}" != 0 ]; }; then
    echo "FAIL: $name: put down whole, it is to keep a strip for its walls and step them in it: a strip of ${rings:-no} rings ($minrings or more wanted); ${trees:-?} trees standing where its wall is to stand; ${wcols:-?} block columns of wall planned, ${wdone:-?} with nothing more to dig or lay, ${wshort:-?} steeper than a ring a lift, ${wwait:-?} waiting for a path; ${bare:-?} sides of its edge bare earth; ${sheer:-?} of ${stone:-?} block columns of stone sheer for more than a lift, ${stair:-0} of them a step of its stair"
    touch "$TMP/failed"
  elif [ $norim = 1 ] && [ "${sheer:-0}" = 0 ]; then
    echo "FAIL: $name: with --no-yard-rim no block column of stone stands sheer (${sheer:-?} of ${stone:-?}): what the rule is for is not found"
    touch "$TMP/failed"
  elif [ $box = 1 ] && { [ "$whole" != 1 ] || [ "$fronts" != 1 ]; }; then
    echo "FAIL: $name: put down whole with its four hundred places $whole (wanted 1), its storehouse fronting its own path $fronts (wanted 1): $(grep -E 'stockyard (put down|refused)|^storehouse at the end' "$TMP/$name.log" | cut -c1-200 | tr '\n' ' ')"
    touch "$TMP/failed"
  elif [ "$size" != 1 ] || [ "${own:-9}" != 0 ]; then
    echo "FAIL: $name: its storehouse's walls $walls: $size (wanted 1); block columns of its own that are not its stockyard's ground: ${own:-?}"
    touch "$TMP/failed"
  elif [ "$noplace" != 1 ] && { [ "$cart" != 1 ] || [ "${salt:-9}" != 0 ]; }; then
    echo "FAIL: $name: the lord's cart before the storehouse $cart (wanted 1), ${salt:-?} lb of salt still in it: $(grep '^cart at the end' "$TMP/$name.log" | cut -c1-120)"
    touch "$TMP/failed"
  elif [ "$noplace" = 1 ] && [ "$nocart" != 1 ]; then
    echo "FAIL: $name: no place before its storehouse takes the lord's cart (one was to be found here): $(grep '^cart at the end' "$TMP/$name.log" | cut -c1-160)"
    touch "$TMP/failed"
  elif [ $along = 0 ] && [ "$turned" = 0 ]; then
    echo "$name: the storehouse stands, nobody died or was said to be starving ($empty member-hours with an empty belly); $wayword$stripword"
  elif [ $along = 1 ] && [ "$turned" = 1 ] && [ "$off" = 0 ] && [ "$grown" = 0 ] && [ "$wall" = 0 ] \
       && [ "${within:-0}" -gt 0 ] && [ "${blocks:-0}" -gt 0 ]; then
    echo "$name: the storehouse stands drawn turned, nobody died or was said to be starving ($empty member-hours with an empty belly); its ground all at its level; in serf-seconds, within it as drawn $within, where its blocks stand $blocks, in a wall as drawn $wall; $wayword$stripword"
  else
    echo "FAIL: $name: the storehouse stands, but: laid out along its path $turned (wanted $along), ground off its level ${off:-?}, grown over ${grown:-?}, in a wall as drawn ${wall:-?}, within it ${within:-?}, where its blocks stand ${blocks:-?}"
    touch "$TMP/failed"
  fi
}
# Three old sites need more than three metres at a corner once the floor
# follows its path. Keep their full construction regressions, including
# trees and the unsnapped oblique stair. Check refusal at the same sites
# with today's floor and rim limits before replaying their old bookings.
WEST="--square 860 880 0 --stockpile-box 860.4 892.4 0 --stockyard-box 843.25 880 2"
SLANT="--no-path-snap --path 1194 1076 1214 1090 --stockyard 1196 1076 1212 1060"
WOOD="--square 880 920 1 --stockyard-box 866.70 933.30 1"
refuse_bank() {
  local name=$1 reason=$2 log="$TMP/refused_$1.log"
  shift 2
  if "$BIN/colony_run" "$@" --days 0.0625 --log-hours 24 > "$log" 2>&1 \
     && grep -Fq "stockyard refused: its ground will not take the storehouse$reason" "$log" \
     && ! grep -q '^stockyard put down:' "$log"; then
    echo "$name: steep stockyard refused at the three metre limit"
  else
    echo "FAIL: $name: expected the steep yard to be refused: $(grep -E 'stockyard (put down|refused)' "$log" | cut -c1-200)"
    touch "$TMP/failed"
  fi
}
bank_reason=". Keep the yard, path and surrounding banks within 3 m of floor level"
stair_sites() {
  # (its stair in a corner of the zone: a square, a stockpile on another side of it, the stockyard against a side where
  # the path lies level at one end of its front and far off its floor at the other)
  site "south of a square, its path level at one corner and eight blocks over its floor at the other" --band-sq --steps 71 64 8 --box --new --square 1238 1058 0 --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 &
  refuse_bank west "$bank_reason" $BAND_SQ $WEST &
  site "west of a square, its path level at one corner and three blocks over its floor at the other" --band-sq --steps 23 24 3 --box --new --no-yard-pad-limit $WEST &
  site "along a square's path at 45 degrees, level at one corner and eight blocks over its floor at the other" --band-sq --steps 76 66 8 --along --box --new --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7 &
  site "east of a square, refused until 2026-11-22: its path level at one corner and five blocks over its floor at the other" --band-sq --steps 42 40 5 --no-cart-place --box --new --square 820 960 0 --stockpile-box 820.4 972.4 0 --stockyard-box 836.75 960 6 &
  wait
}
if [ "${1:-}" = --stairs-only ]; then
  stair_sites
  [ -e "$TMP/failed" ] && FAIL=1
  [ -z "$KEEP" ] && rm -rf "$TMP"
  exit "$FAIL"
fi

# (the first is the slant it was found on, 35 degrees: laid as it is given, --no-path-snap)
refuse_bank slant ": it falls more than 3 m, or lies more than 2 m off its path" $BAND $SLANT --storehouse 10 5 4.5 &
site "beside a path aslant up the hillside" --no-yard-pad-limit $SLANT &
site "beside a path at 45 degrees on the flat, square to the grid (--no-yard-turn)" --band-sw --no-yard-turn --path 1176 1076 1146 1046 --stockyard 1162 1061 1178 1045 &
site "the largest stockyard on the hillside" --path 1194 1076 1224 1076 --stockyard 1196 1075 1221 1050 &
# (laid out along the path: the two corners given span whole metres along and across the path's way; tools/yard_corners.py works them out)
site "along a path at 45 degrees on the flat" --band-sw --along --path 1176 1076 1146 1046 --stockyard 1154.42 1052.17 1176.20 1052.17 &
site "along a path at 45 degrees on ground that falls 3 m, the least there is" --along --path 1194 1076 1224 1046 --stockyard 1206.04 1065.61 1226.41 1065.61 &
wait
site "along a path at 45 degrees on the flat, the largest there is" --band-sw --along --path 1176 1076 1146 1046 --stockyard 1147.35 1045.10 1181.86 1045.10 &
# (put down whole, twenty metres square, held along the path that is there)
site "put down whole on the hillside" --box --path 1194 1076 1224 1076 --stockyard-box 1209 1065.5 4 &
site "put down whole along a path at 45 degrees on the flat, the storehouse 12 m by 8 m" --band-sw --along --box --new --path 1176 1076 1146 1046 --stockyard-box 1168.4 1053.6 5 &
site "put down whole along a path at 45 degrees that falls, the storehouse 12 m by 8 m" --along --box --new --path 1194 1076 1224 1046 --stockyard-box 1207.8 1047.4 3 &
wait
site "put down whole south of the west path, the storehouse 12 m by 8 m" --band-sw --box --new --stockyard-box 1158 1065.5 4 &
site "the largest along a path at 45 degrees on the flat, the storehouse 12 m by 8 m" --band-sw --along --new --path 1176 1076 1146 1046 --stockyard 1147.35 1045.10 1181.86 1045.10 &
wait
stair_sites
# (its floor at its path's level at the lower corner of its front, 2026-11-22: ground the rule before refused, and a far
# corner over two metres)
site "put down whole on the hillside, the storehouse 12 m by 8 m (refused until 2026-11-22): no stair, its far corner over two metres" --no-cart-place --box --new --path 1194 1076 1224 1076 --stockyard-box 1209 1065.5 4 &
# (kept as it was, --no-yard-rim: with the strip its bank asks, four rings, this stockyard is refused, below)
site "north of a square, its floor six blocks under the land's own choice, its far corner over two metres: no stair" --band-sq --no-cart-place --box --new --no-rim --square 840 820 0 --stockpile-box 839.6 807.6 4 --stockyard-box 840 836.75 0 &
# (and the same put-down with the rule: refused in his words, its ground falling more than three metres with its
# box a metre further up the slope)
(
  $BIN/colony_run $BAND_SQ --square 840 820 0 --stockpile-box 839.6 807.6 4 --stockyard-box 840 836.75 0 $EXTRA --days 0.0625 --log-hours 24 > "$TMP/north_refused.log" 2>&1
  if grep -q '^stockyard refused: its ground will not take the storehouse: it falls more than 3 m from end to end' "$TMP/north_refused.log"; then
    echo "north of that square with the strip its bank asks: refused, \"it falls more than 3 m from end to end\""
  elif echo " $EXTRA " | grep -q -- ' --no-yard-rim '; then
    echo "north of that square: put down (--no-yard-rim given: nothing of a strip to refuse it for)"
  else
    echo "FAIL: north of a square, with the strip its bank asks: it was to be refused for its ground's fall: $(grep -E 'stockyard (put down|refused)' "$TMP/north_refused.log" | cut -c1-200)"
    touch "$TMP/failed"
  fi
) &
wait
# ---- at 45 degrees with a bank of two lifts and more: a wall with ledges (Set_Wall_Shut)
NE="--square 1146 1106 1 --stockyard-box 1159.30 1092.70 5"
refuse_bank wood "$bank_reason" $BAND_NOW $WOOD &
site "north-east of a square at 45 degrees, a bank of three lifts" --band-now --rings 2 --along --box --new $NE &
site "in the wood by a square at 45 degrees, a bank of four lifts and trees where its wall is to stand" --band-now --rings 2 --along --box --new --no-yard-pad-limit $WOOD &
# (the first with its walls walked as their blocks lie: a spot that is got to and not back from must be found)
(
  $BIN/colony_run $BAND_NOW $NE --no-wall-shut $EXTRA --days 18 --log-hours 24 --yard-pits > "$TMP/ne_open.log" 2>&1
  p=$(grep '^yard pits: of' "$TMP/ne_open.log" | sed -n 's/.*from the fire, *\([0-9]*\) cannot be got back from.*/\1/p')
  if [ "${p:-0}" -gt 0 ]; then
    echo "north-east of that square with --no-wall-shut: $p spots on its ground or by it can be got to from the fire and not back (the ledges of its wall: what the rule is for)"
  elif echo " $EXTRA " | grep -q -- ' --no-yard-rim '; then
    echo "north-east of that square with --no-wall-shut: no spot that cannot be got back from (--no-yard-rim given: no strip, no ledge)"
  else
    echo "FAIL: north-east of a square at 45 degrees with --no-wall-shut: ${p:-no count of} spots that cannot be got back from (some were to be found: what the rule is for)"
    touch "$TMP/failed"
  fi
) &
# (the second a day and a half in: trees stand where its wall is to stand)
(
  $BIN/colony_run $BAND_NOW --no-yard-pad-limit $WOOD $EXTRA --days 1.5 --log-hours 24 --ring-stats > "$TMP/wood_early.log" 2>&1
  t=$(grep '^steps at the end (the stockyard)' "$TMP/wood_early.log" | sed -n 's/.*; *\([0-9]*\) trees standing where its wall is to stand.*/\1/p')
  if [ "${t:-0}" -gt 0 ]; then
    echo "in the wood by that square, a day and a half in: $t trees standing where its wall is to stand"
  elif echo " $EXTRA " | grep -q -- ' --no-yard-rim '; then
    echo "in the wood by that square, a day and a half in: no strip (--no-yard-rim given)"
  else
    echo "FAIL: in the wood by a square at 45 degrees, a day and a half in: ${t:-no count of} trees standing where its wall is to stand (some were to stand there: what the site is for)"
    touch "$TMP/failed"
  fi
) &
# (the first saved with its ground made, its strip shut and its storehouse part raised, and run on)
$BIN/colony_run $BAND_NOW $NE $EXTRA --days 12 --log-hours 24 > "$TMP/ne_straight.log" 2>&1 &
for d in 4 5 6; do
  $BIN/colony_run $BAND_NOW $NE $EXTRA --days $d --log-hours 24 --ring-stats --save "$TMP/ne_$d.castle" > "$TMP/ne_save_$d.log" 2>&1 &
done
wait
SAVED=""
for d in 4 5 6; do
  l=$(grep '^steps at the end (the stockyard)' "$TMP/ne_save_$d.log")
  w=$(echo "$l" | sed -n 's/.* rings: *\([0-9]*\) block columns of wall.*/\1/p')
  n=$(echo "$l" | sed -n 's/.*), *\([0-9]*\) of them with nothing more to dig or lay.*/\1/p')
  h=$(grep '^storehouse:' "$TMP/ne_save_$d.log" | tail -n 1)
  if [ -n "$w" ] && [ "$w" -gt 0 ] && [ "$n" = "$w" ] && echo "$h" | grep -q 'its \(floor\|frame\|roof\|yard\) [0-9]* %'; then SAVED=$d; SW=$w; SH=$(echo "$h" | sed -n 's/.*on the stockyard, \(its [a-z]* [0-9]* %\).*/\1/p'); break; fi
done
if [ -z "$SAVED" ]; then
  if echo " $EXTRA " | grep -q -- ' --no-yard-rim '; then
    echo "saved with its ground made and its strip shut: no strip (--no-yard-rim given)"
  else
    echo "FAIL: north-east of a square at 45 degrees: at none of its fourth, fifth and sixth days is its strip's wall whole with its storehouse part raised: $(grep -h '^storehouse:' "$TMP"/ne_save_*.log | cut -c1-90 | tr '\n' ' ')"
    FAIL=1
  fi
else
  $BIN/colony_run --seed 1 --load "$TMP/ne_$SAVED.castle" $EXTRA --days $((12 - SAVED)) --log-hours 24 > "$TMP/ne_on.log" 2>&1
  A=$(grep '^state:' "$TMP/ne_straight.log" | tail -n 1)
  B=$(grep '^state:' "$TMP/ne_on.log" | tail -n 1)
  if [ -n "$A" ] && [ "$A" = "$B" ]; then
    echo "north-east of that square, saved on its day $SAVED with all $SW block columns of its strip's wall made, $SH, loaded and run on to its twelfth: the straight run's state"
  else
    echo "FAIL: north-east of a square at 45 degrees, saved on its day $SAVED ($SH): the run on ends at '$B', the straight run at '$A'"
    FAIL=1
  fi
fi
check_hillside_wall
[ -e "$TMP/failed" ] && FAIL=1
[ -z "$KEEP" ] && rm -rf "$TMP"
exit $FAIL
