#!/bin/bash
# The game as it was played from 2026-11-22 to 2026-12-09, as one run of the runner: the layout of
# tools/today_run.sh until the overhaul's first step moved that script to the layout the overhaul gives
# (a square of fifteen metres with its corners its first store, paths side by side, a road to a far
# stockpile), and the second gave a stockpile its pathway round it.  This one holds those off
# (--square-11 --no-paths-beside --no-pile-ring --no-cart-roads), and since 2026-12-11 the stockpile made
# one level too (--no-pile-flat: his own stockpile against the square's north side was stepped in that
# game; made one level it is cut sixteen blocks, as he saw on 2026-11-23 and set aside), and since
# 2026-12-13 the stable against its path (--no-stable-rim: with a strip for its walls its box lies a
# block column or more further from its path, and every place of a cart and a horse with it), and since the
# evening of 2026-12-14 the stockyard against its path too (--no-yard-rim: with a strip for its walls its box
# and its storehouse lie a block column further from its path, and every place in it): it is the game
# the scripts built on it were written for and are tuned to (tools/cart_hauls.sh, deliveries.sh,
# path_sites.sh, rely.sh, rely_out.sh, rely_stable.sh, rely_hand.sh, yard_replace.sh,
# stable_replace.sh), and they go on holding what they held of carts, deliveries and the stockyard on
# it.  Moving each of them to the new layout (their places, their counts) is owed.
#
#   tools/played_before.sh [DAYS] [extra colony_run options]        BIN=dir for another build's programs
#
# Seed 1.  The thirteen who arrive, with jobs (four gatherers, three foresters, two porters, three
# hunters, a cook), founded on a square (1238 1058, squarely: a place with banks, so its walls,
# stair and stepped path are built), a stockpile put down whole against its north side, the
# stockyard put down whole to the south (its storehouse 12 m by 8 m), and housing pulled with its
# path eastward, and (since 2026-11-25) on its second morning a stable put down west of the square, as
# the player puts one down by the tool (--later 24 stable-box: its yard, its building and its pen built
# by the band, the carts drawn into its yard and the horses into its pen, their straw kept).  No option
# turns a rule off: where the eight reference runs are a band of six with
# everything since 2026-11-17 held off (tools/reference_run.sh), this is what John played until 2026-12-09.
# The day's state each midnight, everyone's doing with it (--who), and how the square, the
# stockyard and the cart stand at the end (--box-stats).
#
# (The housing lies east of the square because of what two trials showed, 2026-11-22: with the
# housing pulled westward from 1231 1058 in its place the colony had no cart at all at the end of
# 41 days (35 deer unsalted, 1,510 lb of meat lost), and likewise from 1224 1050 after two days;
# with four other pulls, and with none, it had its cart.  Why was not looked into: nothing of the
# cart is touched, by John's word of that day.  A run with no cart would leave the cart, the salt
# and the curing out of this log.)
cd "$(dirname "$0")/.." || exit 1
BIN=${BIN:-./bin}
# The rules held off here that no save keeps (the others above are kept with the save, or with the zone
# they were said at).  A save of this game loaded with no option runs them, and parts from the straight
# run it was saved from: whoever loads one says them again (`tools/played_before.sh --held` prints them).
#   --no-site-steps (since 2026-12-14): its hovels walled on their own rims however high.  Three of the
#   scripts built on this game pull a second line of housing up the hillside east of the square, where a
#   stepped wall takes a second block column; they are tuned to the game without it.
#   --no-logs-reach (since 2026-12-14): a felled tree's logs at the highest floor a metre beyond its trunk
#   whatever that is.  With the rule on a forester's logs that fell out of reach lie at its feet and are
#   carried in, and the game's course is another from its first such felling.
# Preserve the original basket trips and the weighted search around street corners.
HELD="--earth-loads --no-path-bends --no-site-steps --no-logs-reach --no-corner-meals --no-camp-provisions --no-tool-wear --no-tool-making --no-task-tools"
# Keep the single path and the original cart search together for timed
# replay. cart_approaches runs both layouts with today's wheel checks.
layout="--no-paths-beside --no-pile-ring --no-cart-roads --no-stable-rim --no-yard-rim"
case "${CART_APPROACH:-original}" in
  # The historical paving pass recut treads even on a matching street.
  original) HELD="$HELD --no-door-treads --no-pastures --no-work-crews --no-wall-joins --no-pen-banks --no-cart-tracks --no-whole-bushes" ;;
  narrow) ;;
  paired) layout="" ;;
  *) echo "Unknown cart approach" >&2; exit 2 ;;
esac
[ "$1" = "--held" ] && { echo "$HELD"; exit 0; }
# (STABLE_AT=HOURS: the stable put down so many hours in, not on the second morning: tools/rely_stable.sh)
# (HOUSING_AT=HOURS: the housing pulled so many hours in, not at the founding: tools/rely_hand.sh, where
# no ladder may be stored when the first hovel's roof wants one)
DAYS=${1:-5}; shift
HOUSING=(--housing-pull 1250 1058 1284 1058 2)
[ -n "$HOUSING_AT" ] && HOUSING=(--later "$HOUSING_AT" housing-pull 1250 1058 1284 1058 2)
exec "$BIN/colony_run" --seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 \
  --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 --square-11 --no-pile-flat $layout $HELD \
  --square 1238 1058 0 --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 \
  "${HOUSING[@]}" --later "${STABLE_AT:-24}" stable-box 1224.5 1058 2 \
  --days "$DAYS" --log-hours 24 --who --box-stats "$@"
