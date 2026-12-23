#!/usr/bin/env bash
# Keep a known, short cart route. Task tools must stay enabled from
# founding because the saved tool policy also controls cargo transfers.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Fish cart logs and saves kept in $tmp" >&2' ERR
run() {
    local name=$1
    shift
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --fishing-stats "$@" \
        --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
read -ra held <<<"$(tools/played_before.sh --held | sed 's/--no-task-tools//g')"
run stores --time 7 --winter-store 10 --day 20 --reserve meat 60 \
    --band 13 --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1 \
    "${held[@]}" --square-11 --no-pile-flat --no-paths-beside --no-pile-ring \
    --no-cart-roads --no-stable-rim --no-yard-rim --square 1238 1058 0 \
    --stockpile-box 1238.4 1070.4 0 --stockyard-box 1238 1041 4 \
    --housing-pull 1250 1058 1284 1058 2 --later 24 stable-box 1224.5 1058 2 \
    --supply fish 96 --yard-now --days 3
grep -q '^supplied 96 fish$' "$tmp/stores.log"
run trip --load "$tmp/stores.castle" "${held[@]}" --days 7 --cargo-stats
awk '
$1=="cargo:" {
    if ($13=="FISH") {
        if ($14<1 || $14>2 || $30!="CARRY_FOOD" || $31!=$14) bad=1
        if ($26=="NOTHING") walking[$5]++
    }
    if ($26=="FISH") {
        if ($27<1 || $27>2 || $28<0 || $28>1) bad=1
        if ($5=="LOAD_CART" && ($13!="FISH" || $14!=$27)) bad=1
        if ($5=="UNLOAD_CART" && ($14!=0 || $22<$27)) bad=1
        passing[$5]++
    }
}
$1=="fish" && $2=="supply:" { accounted=($4+$6+$8+$10==96) }
END {
    if (bad || !accounted || !walking["LOAD_CART"] || !walking["UNLOAD_CART"] ||
        !passing["LOAD_CART"] || !passing["UNLOAD_CART"]) exit 1
    print "Fish stayed in hand to and from the cart. All 96 accounted for."
}' "$tmp/trip.log"
rm -rf "$tmp"
