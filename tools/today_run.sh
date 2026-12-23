#!/bin/bash
# The game as it is played today, as one run of the runner: every rule at its default.
#
#   tools/today_run.sh [DAYS] [extra colony_run options]        BIN=dir for another build's programs
#
# Seed 1.  The thirteen who arrive, with jobs (four gatherers, three foresters, two porters, three
# hunters, a cook), on the layout the overhaul of 2026-12-09 gives (John's pages and words of that day):
# founded on a square of fifteen metres (1222 1050, squarely), whose corners are its first store, with no
# stockpile put down at the start; the stockyard put down whole to the south (its own path beside the
# square's), housing pulled with its path eastward, on its second morning a stable put down west of the
# square, and on its third a road ordered from the end of the stockyard's own path 82 m west with a
# stockpile put down beside its far end an hour later, by the wood, and designated a lumber yard an hour
# after that (since 2026-12-10: its campfire is built).  No option turns a rule off: where the eight
# reference runs are a band of six with everything since 2026-11-17 held off (tools/reference_run.sh),
# this is what John plays.  The day's state each midnight, everyone's doing with it (--who), and how the
# square, the stockyard and the cart stand at the end (--box-stats).
#
# (Until 2026-12-09 the game was played at 1238 1058, on a square of eleven metres with a stockpile
# against its north side: tools/played_before.sh, which the scripts written for that layout still run.
# That place takes no square of fifteen metres: its ground lies two metres off its middle's, and a
# square takes a metre and a half.  This one is the nearest middle of a grid of four metres round it that
# takes one with the stockyard to its south and the stable to its west; the carts arrive on its west side
# and the stable, put down a day later, is taken there.)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
DAYS=${1:-5}; shift
exec "$BIN/colony_run" --seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 \
  --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 \
  --square 1222 1050 0 --stockyard-box 1222 1030.5 4 --housing-pull 1236 1050 1270 1050 2 \
  --later 24 stable-box 1206.5 1050 2 --later 54 road 1212 1041 1130 1041 --later 55 stockpile-box 1140 1035.5 4 \
  --later 56 lumber-yard 1140 1035.5 \
  --days "$DAYS" --log-hours 24 --who --box-stats "$@"
