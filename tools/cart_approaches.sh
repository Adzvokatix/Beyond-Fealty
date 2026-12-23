#!/bin/bash
# Same hill and orders as cart_hauls. Use today's wheel and stair checks
# on the original single path and with a second lane beside the square.
# Keep the historical stable footprint and order of construction in both
# layouts. Today's cart rules still have to find every paired approach.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
jobs=()
for site in narrow paired; do
  CART_APPROACH=$site tools/played_before.sh 23.75 --store-stats --no-work-crews --no-pastures > "$work/$site" 2>&1 &
  jobs+=("$!")
done
for pid in "${jobs[@]}"; do wait "$pid"; done

for site in narrow paired; do
  log="$work/$site"
  echo "$site"
  grep '^staging:\|^carts in tow:' "$log"
  grep -q '^state:' "$log"
  grep '^food:' "$log" | tail -1 | grep -q '13 living'
  grep -q "^the stable:.*2 horses in it.*2 carts" "$log"
  grep -q '^carts in tow: .*pen or building for 0 s, its bed or its horse over one for 0 s.*turned about where they stood 0 times' "$log"
done
grep -q '^carts in tow:.*none found 0 times' "$work/paired"
grep -Eq '^staging:.*on [1-9][0-9]* trips with a cart, which took [1-9]' "$work/paired"
grep -Eq '^staging:.*set out for [1-9][0-9]* loads off stockpiles by hand, for it, and on 0 trips with a cart' "$work/narrow"
