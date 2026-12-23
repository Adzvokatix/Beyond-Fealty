#!/bin/bash
# The reference run: seed 1, the reference stake and camp, the standard band
# (two gatherers, a forester, two hunters, a cook: six, where thirteen arrive
# in the game since 2026-11-17), nothing stored, from summer's fifth day at
# seven.  reference_run.sh [DAYS] [extra colony_run options]
# (--no-pile-flat beside --no-steep-refuse since 2026-12-11, when a stockpile came to be made one level
# where it is put down by default: its stockpile stepped, each place by itself, as it was.  And
# --no-feet-down since 2026-12-12: one who stops over a hole in its cell of the walking map is left there,
# as it was; with the rule on one of the eight logs moves, stage 5a's.  And --no-logs-reach since
# 2026-12-14: a felled tree's logs at the highest floor a metre beyond its trunk whatever that is, as it
# was; with the rule on all eight move, a tree's logs that fell on another tree's top lying at its
# feller's feet and carried in.)
cd "$(dirname "$0")/.." || exit 1
DAYS=${1:-5}; shift
# These archived camps predate levelling in place.
exec ./bin/colony_run --earth-loads --seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 \
  --stockpile-least 0 --no-overflow --last-places 0 --one-to-a-bush --no-storehouse --no-path-level --no-roof-timbers --no-window-timber --no-reach-out --no-zigzag --no-paths-meet --no-path-clear --no-door-meet --no-build-help --no-place-level --no-cart-room --no-step-at-edge --no-steep-refuse --no-pile-flat --no-feet-down --no-logs-reach --no-wood-reach --no-house-turn --no-arrival --cart-pull --stockpile 1180 1070 1190 1075 --camp 1172 1082 \
  --band 6 --gatherers 2 --foresters 1 --hunters 2 --cooks 1 \
  --day 20 --time 7 --days "$DAYS" --log-hours 24 --no-tool-wear --no-tool-making --no-task-tools "$@"
