#!/usr/bin/env bash
# The same angled yard ordered at different hours. Both carts used to
# park even when the horse or bed swept through the pen on the way in.
# Keep current path, square and cart rules for all three orders.
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C
bin=${BIN:-./bin}
work=$(mktemp -d)
trap 'if [ "$?" = 0 ]; then rm -rf "$work"; else echo "Stable entry logs in $work" >&2; fi' EXIT
band=(--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13
      --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1
      --square 840 840 1 --stockpile-box 831.4 831.4 3 --stockyard-box 851.92 851.92 7)

hours=(18 24 36)
for hour in "${hours[@]}"; do
  # --who records even one tick of overlap. The final tow summary rounds
  # to seconds, so keep both and sample through the last morning.
  "$bin/colony_run" "${band[@]}" --workers "${CASTLE_RUN_WORKERS:-2}" --later "$hour" stable-box 831.5 848.7 3 \
    --days 4 --log-hours 1 --who --duty-stats --store-stats --box-stats --stable-stats --verge-stats >"$work/$hour.log" 2>&1 &
  jobs[$hour]=$!
done

failed=0
for hour in "${hours[@]}"; do
  log="$work/$hour.log"
  if ! wait "${jobs[$hour]}"; then
    tail -10 "$log"
    failed=1
    continue
  fi

  awk -v hour="$hour" -v orders="$work/orders" '
    function complete(label,    pos, a) {
      pos = index($0, label)
      if (!pos) return 0
      split(substr($0, pos + length(label)), a, /[ ,]/)
      return a[1] > 0 && a[2] == "of" && a[1] == a[3]
    }
    /^stockpile put down:/ { pile = 1 }
    /^stockyard put down:/ { yard = 1 }
    /^later, after .* stable put down:/ { placed = pile && yard && $3 + 0 == hour }
    /^duty: .* leading a horse with the (kit|lord.s) cart to the stable$/ {
      cart = /with the kit cart/ ? "kit" : "lord"
      if (!first) first = cart
      seen[cart] = 1
    }
    /^the stable: / {
      parked = /its building and its pen stand/ && /; 2 horses in it( \([12] in its stalls\))?, 2 carts;/
      closed = complete("fence on ") && (!/bank enclosing/ || complete("bank enclosing "))
      turn = $0
      sub(/^.*a cart in tow turned at most /, "", turn)
      sub(/ degrees in a step;.*/, "", turn)
    }
    /^  who:/ { sampled = 1 }
    /^  a cart.s bed or its horse over a stable.s pen or building:/ {
      split($0, count, ": ")
      overlap = count[2] + 0
      crossed = 1
    }
    /^carts in tow: / { clear = /pen or building for 0 s, its bed or its horse over one for 0 s;/ }
    /^the stable beside a path at 45 degrees:/ {
      walls = /walked where its building is drawn for [1-9][0-9]* s:/ && /serf-seconds 0, horse-seconds 0;/
      joined = /its fence and bank [1-9][0-9]* block columns in 1 piece\(s\) side to side/
    }
    /^between the stable and a path beside it/ {
      split($0, v, ": ")
      split(v[2], a, " ")
      verge = a[1] > 0 && a[1] == a[7] && /, 0 left as a bank$/
    }
    /^between the paths and the zones beside them/ { laid = /, 0 earth still to lay,/ }
    END {
      clear = clear && sampled && !crossed
      both = seen["kit"] && seen["lord"]
      if (both) print first >> orders
      ok = both && placed && parked && closed && joined && walls && clear && verge && laid &&
           turn ~ /^[0-9]+([.][0-9]+)?$/ && turn + 0 <= 12
      printf "%s %dh: %s first, parked %d, max turn %s degrees, overlap %d ticks, clear tow %d, clear walls %d, closed fence %d, verge laid %d\n",
             ok ? "ok" : "FAIL", hour, first, placed && parked, turn, overlap, clear, walls, closed && joined, verge && laid
      exit !ok
    }
  ' "$log" || failed=1
done
# Construction time can change who gets there first. Both approaches
# must still be exercised through the same gate.
if ! grep -qx kit "$work/orders" || ! grep -qx lord "$work/orders"; then
  echo 'FAIL stable entrance must be tested with each cart leading' >&2
  failed=1
fi
exit "$failed"
