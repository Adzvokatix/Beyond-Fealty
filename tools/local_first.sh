#!/bin/bash
# A load from the lumber yard serves construction before the staging.
# The hour at which a second row of houses starts determines whether a
# hovel is short of that cargo. Try twelve orders from one common morning.
# Save when the loaded cart actually turns, even between half-hour reports.
# Reloading resets the delivery counter, isolating this trip from earlier
# runs out of the storehouse. See docs/systems/colony.md.
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C
BIN=${BIN:-./bin}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run() {
    local name=$1
    shift
    # The 16-load departure depends on the timing of walks to the
    # square, felling, earth baskets and the cook's tool trips. Keep
    # those timings through each reload, including the flat paddock and
    # route search. Check today's crews and cart independently below.
    if [[ $name != live ]]; then
        set -- "$@" --no-pastures --no-work-crews --no-wall-joins --no-pen-banks --no-cart-tracks --no-whole-bushes
    fi
    if [[ $name != plain && $name != live ]]; then
        # Door treads and landing walls change walking times. On the
        # 07:15 opening, hour 407.25 puts the crock in hand at 7,165 s
        # from the morning save, the meal at 7,236 s and the full
        # diversion at 7,344 s. Keep this timing on both sides of the
        # local-first comparison. Plain and live keep today's landings.
        set -- "$@" --no-night-rack --no-path-bends --no-timber-clearance --earth-loads \
            --no-door-treads --no-landing-walls
    fi
    "$@" --store-stats --log-hours 24 >"$tmp/$name.log" 2>&1 || { tail -6 "$tmp/$name.log"; return 1; }
}
firsts() { sed -nE 's/^deliveries: .*to a hovel first: *([0-9]+) trips.*/\1/p' "$tmp/$1.log" | tail -1; }
put() { sed -nE 's/^deliveries: .* ([0-9]+) loads put down at a hovel.s door.*/\1/p' "$tmp/$1.log" | tail -1; }
# One game hour takes sixty simulation seconds. Use the same whole
# second for the order and each reload, including the quarter hour.
order_second() { awk -v h="$1" 'BEGIN {printf "%.0f", (h-288)*60}'; }
pull() {
    local name=$1 h=$2 at
    at=$(order_second "$h")
    shift 2
    if [[ $name != off ]]; then
        set -- --save-local-cart "$tmp/$name.castle" \
            --cargo-stats --crock-stats --save-crock "$tmp/$name.crock.castle" --save-camp-meal "$tmp/$name.meal.castle" \
            --save "$tmp/$name.end.castle" "$@"
    fi
    run "$name" "$BIN/colony_run" --seed 1 --load "$tmp/before.castle" \
        --days "$(awk -v s="$at" 'BEGIN {printf "%.12f", s/1440+3}')" \
        --later "$(awk -v s="$at" 'BEGIN {printf "%.12f", s/60}')" housing-pull 1222 1060 1222 1095 2 "$@"
}

# Recreate the morning with the original house-building timetable so
# the full cart still meets a hungry handler and a short house. Detours
# are a run option. All twelve orders and every reload use them.
run before tools/today_run.sh 12 --time 7.25 --no-site-detours --save "$tmp/before.castle"
run plain tools/today_run.sh 17 --site-map &
plain=$!
# Two layouts at a time so the gate can keep running other checks.
# Later orders catch a camp collection after the first house delivery.
hours=({300..390..10} 407.25 418)
for ((j=0; j<${#hours[@]}; j+=2)); do
    pull "${hours[j]}" "${hours[j]}" &
    first=$!
    pull "${hours[j+1]}" "${hours[j+1]}"
    wait "$first"
done
wait "$plain"
if [[ $(firsts plain) != 0 ]]; then
    echo "FAIL: unexpected camp diversion in the plain seventeen days"; exit 1
fi
# Sample the current opening independently, then check the on-site
# deliveries during the full trip. Count only actual occupied beds.
check_stacks() {
    if ! awk '/^site samples:/ {
         print $0
         ok=($4>0 && $6>0 && $8>0 && $10==0 && NF==10)
    } END {exit !ok}' "$tmp/$1.log"; then
        grep '^near stock:' "$tmp/$1.log" || true
        echo "FAIL: missing site supplies, unsplit logs or a builder on a stack in $1"; exit 1
    fi
}
check_stacks plain
# A shared crew can now need local freight by day 17. Follow any such
# trips all the way to a usable door instead of requiring an empty cart.
run live tools/today_run.sh 17 --site-map
check_stacks live
if [[ -z $(firsts live) ]] || ! grep -q '^deliveries: .*no way found to a hovel.s drop: 0 times' "$tmp/live.log" ||
   (( $(firsts live) > 0 && $(put live) == 0 )); then
    echo "FAIL: missing cart report or door delivery in the current opening"; exit 1
fi
chosen=
count=0
for h in "${hours[@]}"; do
    trips=$(firsts "$h")
    if [[ -z $trips ]] || ! grep -q '^colony: .* 13 living' "$tmp/$h.log"; then
        echo "FAIL: housing at hour $h, missing cart report or settlers"; exit 1
    fi
    if ! grep -q '^deliveries: .*no way found to a hovel.s drop: 0 times' "$tmp/$h.log"; then
        echo "FAIL: blocked door at hour $h"; exit 1
    fi
    if ((trips > 0)); then
        count=$((count+1))
        # Follow the first delivery to the new row so the meal save
        # precedes the split stacks, ties and trays checked below.
        if [[ -z $chosen && -s $tmp/$h.meal.castle && -s $tmp/$h.castle ]] &&
            grep -q '^camp cart: .* already delivered 0$' "$tmp/$h.log" &&
            grep -Eq '^turns skipped: fire [1-9]' "$tmp/$h.log" &&
            grep -q '^cargo: .* loads 16 ' "$tmp/$h.log"; then
            chosen=$h
        fi
    fi
done
if [[ -z $chosen ]]; then
    echo "FAIL: no full cart served a hovel after a camp meal and a turn past the hearth"; exit 1
fi

# A load changes hands only beside the rail. Track the whole walk,
# including the empty-handed return past the horse. Allow a centimetre
# at the boundary for the rounded coordinates in the trace.
check_freight() {
    local expect_trays=$1
    shift
    awk -v expect_trays="$expect_trays" '
        /^cargo:/ {
            id=FILENAME SUBSEP $4
            if ($8 > -1.34 && $8 < 3.44 && $9 > -0.89 && $9 < 0.89) bad=1
            if ($21 != "units" || $23 != "slots" || $11 != $24) bad=1
            if ($13 == "STONE") {
                if ($29 != "hands" || $30 !~ /^(LIFT|CARRY|SET)_STONES$/ || $31 != $14) bad=1
                if ($30 == "LIFT_STONES") lifted++
                if ($30 == "CARRY_STONES") carried++
                if ($30 == "SET_STONES") lower++
                trays++
            } else if ($30 == "LIFT_STONES") {
                if ($31) bad=1
                empty++
            }
            if ($2 == tick[id]+1 && $22 != units[id]) {
                # The last visible bundle before the transfer matches
                # what leaves the hands or appears in them a tick later.
                if (phase[id] < 0.8 || moving[id] != ($5 == "LOAD_CART" ? kind[id] : $13) ||
                    quantity[id] != ($5 == "LOAD_CART" ? held[id] : $14)) bad=1
                side=($9 < 0 ? -$9 : $9)
                if ($8 < -0.491 || $8 > 0.151 || side < 0.869 || side > 1.171) bad=1
                if ($5 == "LOAD_CART") {
                    if ($22-units[id] != held[id] || !held[id] || $14) bad=1
                    loaded++
                } else {
                    if (units[id]-$22 != $14 || held[id] || !$14) bad=1
                    unloaded++
                }
            }
            if (bad) {print "FAIL:", FILENAME, $0; exit 1}
            tick[id]=$2; units[id]=$22; held[id]=$14; kind[id]=$13
            moving[id]=$26; quantity[id]=$27; phase[id]=$28
            samples++
        }
        END {
            if (bad || !loaded || !unloaded) exit 1
            if (expect_trays && (!empty || !lifted || !carried || !lower)) {
                print "FAIL: missing tray pose at stack, lift, walk or delivery:", empty+0, lifted+0, carried+0, lower+0
                exit 1
            }
            print samples, "ticks clear of the team,", loaded, "loads on and", unloaded, "off at the rail,", trays+0, "tray ticks."
        }
    ' "$@"
}
check_freight 1 "$tmp"/[0-9]*.log

h=$chosen
pull off "$h" --no-local-first &
off=$!
# Capture the first turn after the diversion. The same handler can
# already have turned an empty cart on the way to collect the crock.
run resumed "$BIN/colony_run" --seed 1 --load "$tmp/$h.castle" --days 0.25 --who \
    --save-hand-turn "$tmp/$h.wheel.castle"
wait "$off"
already=$(awk '/^camp cart:/ {print $NF; exit}' "$tmp/$h.log")
end=$(put "$h")
arrived=$(put resumed)
if [[ $(firsts off) != 0 || -z $already || -z $end || -z $arrived ]] || ((end <= already || arrived == 0)); then
    echo "FAIL: hour $h, deliveries before departure $already, at end $end, after reload $arrived, diversions with --no-local-first $(firsts off)"
    exit 1
fi
echo "Camp cart turned in $count of ${#hours[@]} layouts. Housing at hour $h, $arrived loads delivered after resuming the trip."
echo "All 13 settlers live. No diversion with --no-local-first or in the plain seventeen days."

# Resume a second time with the shafts in the stockhand's hands. Exercise
# a real crowded yard, then require even the final save bytes to agree.
wheel=$chosen
ordered=$(order_second "$wheel")
finish=$((ordered+3*1440))
departure=$(awk '/^camp cart:/ {print $3; exit}' "$tmp/$wheel.log")
elapsed=$(awk '/^shafts:/ {print $2; exit}' "$tmp/resumed.log")
handler=$(awk '/^shafts:/ {print $8; exit}' "$tmp/resumed.log")
if [[ -z $departure || -z $elapsed || $elapsed == 0 || ! -s $tmp/$wheel.wheel.castle ]] ||
    ! grep -Fqx "cart | Handling | $handler" "$tmp/resumed.log" ||
    ! grep -Fqx 'cart | Cargo | 16 loads' "$tmp/resumed.log" ||
    ! grep -Eq '^cart \| On board \| [1-9][0-9]* wood$' "$tmp/resumed.log" ||
    ! grep -Fqx 'cart | Turn | turning the cart about by hand' "$tmp/resumed.log" ||
    ! grep -q '^turned about by hand: .*ground a cart does not go over for 0 s;' "$tmp/$wheel.log"; then
    grep -E '^(cart \||shafts:|turned about by hand:)' "$tmp/resumed.log"
    echo "FAIL: wrong handler, turn or ground at hour $wheel"; exit 1
fi
turn=$((departure+elapsed))
left=$((finish-turn))
run wheel "$BIN/colony_run" --seed 1 --load "$tmp/$wheel.wheel.castle" --workers 1 \
    --days "$(awk -v s="$left" 'BEGIN {printf "%.12f",s/1440}')" --save "$tmp/wheel.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/wheel.end.castle"
if [[ -z $(put wheel) || $(put wheel) == 0 ]] ||
    ! grep -Eq '^carts in tow: .*turned at most ([0-9]|10) degrees in a step; .*turned about where they stood 0 times' "$tmp/wheel.log"; then
    grep -E '^(deliveries:|carts in tow:)' "$tmp/wheel.log"
    echo "FAIL: cart snapped round or missed the delivery after the turn"; exit 1
fi
echo "$handler swung the full cart clear. Reloading mid-turn gave the same final save."

# On the way out the stockhand walks to the pot, alone. Watch the
# parked positions and headings, then follow the same ration to camp.
if ! awk '
    /^crock:/ {
        if (!cart && $6 == "FETCH_CROCK") cart=$5
        if ($5 != cart || served) next
        if ($6 != "NO_TASK" && $6 != "SEEK_ROOM") {
            dx=$14-$18; dy=$15-$19
            along=dx*cos($21)+dy*sin($21); across=dy*cos($21)-dx*sin($21)
            # A handler swinging the shafts stands where the horse
            # was. The bed stays out of bounds, even with no horse.
            end=3.44
            if ($22 != "horse" && $6 ~ /^(TAKE_SHAFTS|SWING_BY_HAND|RETURN_TO_HORSE)$/) end=2.48
            if (along > -1.34 && along < end && across > -0.89 && across < 0.89) bad=1
        }
        if ($6 == "FETCH_CROCK" || $6 == "BRING_CROCK") {
            stand=$18 " " $19 " " $20 " " $21 " " $23 " " $24 " " $25 " " $26
            if (!samples++) parked=stand
            if (stand != parked || $22 != "horse" || $28 != "FALSE" || $8 != 0) bad=1
            if ($6 == "BRING_CROCK") n=$10
        } else if ($6 == "SERVE_CAMP") {
            if (!aboard || $10 != n || $8 != 0) bad=1
            served=1
        } else if ($8 > 0) {
            if ($8 != n || $10 != 0) bad=1
            aboard=1
        }
    }
    END {exit !(samples>1 && n>0 && served && !bad)}
' "$tmp/$wheel.log" || ! grep -Eq '^carts in tow: .*turned at most ([0-9]|10) degrees in a step;' "$tmp/$wheel.log"; then
    echo "FAIL: the team followed its handler for stew or the crock changed hands incorrectly"; exit 1
fi
s=$(awk '/^crock saved:/ {print $3; exit}' "$tmp/$wheel.log")
if [[ -z $s || ! -s $tmp/$wheel.crock.castle ]] || ((s <= ordered)); then
    echo "FAIL: no crock saved in hand after placing the houses"; exit 1
fi
left=$((finish-s))
run crock "$BIN/colony_run" --seed 1 --load "$tmp/$wheel.crock.castle" --workers 1 --yard-stats \
    --days "$(awk -v s="$left" 'BEGIN {printf "%.12f",s/1440}')" --save "$tmp/crock.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/crock.end.castle"
if ! grep -Eq '^camp meals at the end: .* [1-9][0-9]* stew points delivered' "$tmp/crock.log"; then
    echo "FAIL: the crock did not reach the camp after reload"; exit 1
fi
echo "The team waited. Stew went from hands to cart to camp, with the same final save after the trip."

# The first serving changes neither the team nor its load across a save.
meal=$(awk '/^meal saved:/ {print $3; exit}' "$tmp/$wheel.log")
if [[ -z $meal || ! -s $tmp/$wheel.meal.castle ]] || ((meal <= s || meal >= departure)); then
    echo "FAIL: no meal between collecting the crock and loading the cart"; exit 1
fi
left=$((finish-meal))
days=$(awk -v s="$left" 'BEGIN {printf "%.12f",s/1440}')
run meal "$BIN/colony_run" --seed 1 --load "$tmp/$wheel.meal.castle" --workers 1 --yard-stats \
    --days "$days" --cargo-stats --site-map --save-stack-lift "$tmp/lifting.castle" \
    --save-site-drop "$tmp/down.castle" --save-foot-drop "$tmp/porter.castle" --save "$tmp/meal.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/meal.end.castle"
check_stacks meal
# The delivery comparison ends three days after the pull. The same
# hovel can still be waiting for its last stones then. Follow its
# actual ledger through framing and dressing without moving the
# cart, meal and porter replay checkpoints.
run finish "$BIN/colony_run" --seed 1 --load "$tmp/meal.end.castle" --workers 1 \
    --days 2.5 --site-map
awk -f tools/site_use.awk "$tmp/meal.log" "$tmp/finish.log"
if ! awk '/^camp meals at the end:/ && $8 > $12 && $12 > 0 {ok=1} END {exit !ok}' "$tmp/meal.log"; then
    echo "FAIL: no ration taken at the camp or nothing left for camp workers"; exit 1
fi

# Interrupt a real lift between the stack and shoulder. No travel,
# reservation or handling time may be lost when the worker comes back.
lift=$(awk '/^stack saved:/ {print $3; exit}' "$tmp/meal.log")
if [[ -z $lift || ! -s $tmp/lifting.castle ]] || ((lift >= departure-meal)); then
    echo "FAIL: no log in motion between the camp meal and departure"; exit 1
fi
run lifting "$BIN/colony_run" --seed 1 --load "$tmp/lifting.castle" --workers 1 --cargo-stats \
    --days "$(awk -v s="$((left-lift))" 'BEGIN {printf "%.12f",s/1440}')" --save "$tmp/lifting.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/lifting.end.castle"
# The snapshot can be several logs into the trip. Check the whole
# trip, then compare every cargo tick from the interruption onward.
# One log changes hands when the handling stroke ends in either direction.
awk '
    /^cargo:/ {
        if (!cart) cart=$4
        if ($4!=cart) next
        if ($33) {
            if ($32!="stack" || !$34 || ($5=="LOAD_CART" ? $14!=0 : $13!="WOOD" || $14!=1)) bad=1
            if (place && (place!=$33 || slot!=$34 || phase>$35)) bad=1
        } else if (place) {
            if (phase<0.8 || tick+1!=$2) bad=1
            if ($5=="LOAD_CART") {
                if ($13!="WOOD" || $14!=1) bad=1
                picked++
            } else {
                if ($14!=0) bad=1
                set_down++
                if ($11==0) exit
            }
        }
        tick=$2; place=$33; slot=$34; phase=$35
    }
    END {
        if (bad || picked!=16 || set_down<1) {
            print "FAIL: stack transfer during the camp trip", picked+0, set_down+0
            exit 1
        }
        print picked, "logs lifted,", set_down, "placed by hand at the yard."
    }
' "$tmp/meal.log"
start=$(awk '/^cargo:/ {print $2; exit}' "$tmp/lifting.log")
[[ -n $start ]]
awk -v start="$start" '/^cargo:/ && $2>=start' "$tmp/meal.log" >"$tmp/after-lift"
grep '^cargo:' "$tmp/lifting.log" >"$tmp/after-load"
cmp "$tmp/after-lift" "$tmp/after-load"
echo "Resuming a lift by the end of the log gave the same final save."

# Follow the five logs diverted from the first cart into the same
# house. Subsequent loads include stone and ties from the yard.
awk '
    /^on stock:/ { print; bad=1 }
    /^cargo:/ {
        if (!cart) cart=$4
        if ($40=="site") {
            if ($5!="UNLOAD_CART" || $13!=$36 || $14!=$37 || $33!=0 || $34<1 || $39<$37) bad=1
            if (site[$4] && (site[$4]!=$41 || slot[$4]!=$34 || phase[$4]>$35)) bad=1
            site[$4]=$41; slot[$4]=$34; phase[$4]=$35; tick[$4]=$2; kind[$4]=$13
        } else if (site[$4]) {
            if (phase[$4]<0.8 || tick[$4]+1!=$2 || $14!=0) bad=1
            if ($4==cart && kind[$4]=="WOOD" && logs<5) {
                if (!house) house=site[$4]
                if (site[$4]!=house || slot[$4]!=++logs) bad=1
            }
            if (kind[$4]=="STRAW") ties++
            site[$4]=0
        }
    }
    END {
        if (bad || logs!=5 || !ties) {
            print "FAIL: delivery strokes, logs", logs+0, "ties", ties+0
            exit 1
        }
        print logs, "logs set down at house", house, "and", ties, "ties delivered on site."
    }
' "$tmp/meal.log"
down=$(awk '/^delivery saved:/ {print $3; exit}' "$tmp/meal.log")
if [[ -z $down || ! -s $tmp/down.castle ]] || ((down<=departure-meal)); then
    echo "FAIL: no site delivery in progress after leaving camp"; exit 1
fi
run down "$BIN/colony_run" --seed 1 --load "$tmp/down.castle" --workers 1 --cargo-stats --site-map \
    --days "$(awk -v s="$((left-down))" 'BEGIN {printf "%.12f",s/1440}')" --save "$tmp/down.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/down.end.castle"
start=$(awk '/^cargo:/ {print $2; exit}' "$tmp/down.log")
[[ -n $start ]]
awk -v start="$start" '/^cargo:/ && $2>=start' "$tmp/meal.log" >"$tmp/after-set"
grep '^cargo:' "$tmp/down.log" >"$tmp/after-load"
cmp "$tmp/after-set" "$tmp/after-load"
# Reloading emits one opening balance per live house. Compare all
# changes after the opening sample with the uninterrupted build.
first=$(awk '/^site use:/ {print $3; exit}' "$tmp/down.log")
[[ -n $first ]]
for log in meal down; do
    awk -v t="$first" '/^site use:/ && $3>t' "$tmp/$log.log" >"$tmp/$log.use"
done
cmp "$tmp/meal.use" "$tmp/down.use"
echo "Resuming a delivery gave the same cargo ticks, building materials and final save."

# The house across the lane receives full and partial ties, then
# stones by hand. Observe the last tick with the goods and the first
# tick without them, including any surplus carried back to storage.
awk '
    /^on foot:/ {
        id=$4
        if (site[id] && ($3!=tick[id]+1 || site[id]!=$6 || held[id]!=$10 || kind[id]!=$9)) bad=1
        if ($8=="TRUE" && $12==$10) {
            if ($9=="STONE") {
                if ($16!="SET_STONES") bad=1
            } else {
                if ($18!=$6 || $19<1 || phase[id]>$20) bad=1
                phase[id]=$20
            }
        }
        site[id]=$6; direct[id]=$8; kind[id]=$9; held[id]=$10
        want[id]=$12; got[id]=$14; tick[id]=$3
    }
    /^after drop:/ {
        id=$4
        if ($3!=tick[id]+1 || $6!=site[id] || $7!=kind[id] ||
            $9-got[id]!=want[id] || $12!=held[id]-want[id] ||
            $11!=($12 ? kind[id] : "NOTHING")) bad=1
        if (direct[id]=="TRUE" && want[id]==held[id]) {
            if ($7=="STONE") trays++
            else if (phase[id]<0.8) bad=1
            else if ($7=="STRAW") {
                if (held[id]<6) part++
                else full++
            }
        }
        if (bad) { print "FAIL:", $0; exit 1 }
        site[id]=phase[id]=0
        paid++
    }
    END {
        if (bad || !trays || !part || !full) {
            print "FAIL: missing or incorrect hand delivery", trays+0, part+0, full+0
            exit 1
        }
        print paid, "hand deliveries balanced, including", trays, "trays and full and partial ties."
    }
' "$tmp/meal.log"
foot=$(awk '/^porter saved:/ {print $3; exit}' "$tmp/meal.log")
if [[ -z $foot || ! -s $tmp/porter.castle ]] || ((foot>=left)); then
    echo "FAIL: no hand delivery in progress"; exit 1
fi
run porter "$BIN/colony_run" --seed 1 --load "$tmp/porter.castle" --workers 1 --cargo-stats \
    --days "$(awk -v s="$((left-foot))" 'BEGIN {printf "%.12f",s/1440}')" --save "$tmp/porter.end.castle"
cmp "$tmp/$wheel.end.castle" "$tmp/porter.end.castle"
start=$(awk '/^on foot:/ {print $3; exit}' "$tmp/porter.log")
[[ -n $start ]]
awk -v start="$start" '/^(on foot:|after drop:)/ && $3>=start' "$tmp/meal.log" >"$tmp/after-foot"
grep -E '^(on foot:|after drop:)' "$tmp/porter.log" >"$tmp/after-load"
cmp "$tmp/after-foot" "$tmp/after-load"
echo "Resuming a hand delivery mid-stroke gave the same transfers and final save."

# A covered bay between two occupied places needs an accessible end
# on the aisle. Follow each bundle from both hands on the tie until the
# same amount leaves the worker at the rail. A later call can use a
# different bay. A house can need just one bundle after the camp meal,
# so check every layout. Never pair lifts across two runs of a cart.
awk '
    /^cargo:/ && $5 == "LOAD_CART" {
        id=FILENAME SUBSEP $4
        if ($36 == "STRAW") {
            if (!$33 || $34 != int(($39+5)/6) || $37<1 || $37>6 || $37>$39 || $14) bad=1
            if (place[id] && (place[id]!=$33 || slot[id]!=$34 || phase[id]>$35 || amount[id]!=$37)) bad=1
            place[id]=$33; slot[id]=$34; phase[id]=$35; amount[id]=$37; last[id]=$2
        } else if (place[id]) {
            if ($2!=last[id]+1 || phase[id]<0.8 || $13!="STRAW" || $14!=amount[id]) bad=1
            if (old[id]==place[id] && previous[id]==slot[id]+1) consecutive++
            old[id]=place[id]; previous[id]=slot[id]; place[id]=0
            lifted++; in_hand[id]=$14
        }
        if (in_hand[id] && $14==0) {
            if ($22!=bed[id]+in_hand[id]) bad=1
            in_hand[id]=0; loaded++
            if (FILENAME == ARGV[1]) after_meal++
        }
        bed[id]=$22
        if (bad) { print "FAIL: straw transfer", $0; exit 1 }
    }
    END {
        if (bad || !consecutive || !after_meal || lifted!=loaded) {
            print "FAIL: no consecutive bundles from an open aisle", lifted+0, loaded+0
            exit 1
        }
        print loaded-after_meal, "straw bundles across the layouts and", after_meal, "on the meal replay."
    }
' "$tmp/meal.log" "$tmp"/[0-9]*.log

# Eight loads leave stacks beside the hearth that a full cart clears.
# Check the first delivery before the smaller cart starts a second trip.
until_drop=$((departure+240-meal))
run crowded "$BIN/colony_run" --seed 1 --load "$tmp/$wheel.meal.castle" \
    --days "$(awk -v s="$until_drop" 'BEGIN {printf "%.12f",s/1440}')" \
    --no-cart-sixteen --cargo-stats --save-hand-turn "$tmp/crowded.castle" --save "$tmp/first.end.castle"
# This shorter trip carries only wood.
check_freight 0 "$tmp/crowded.log"
if ! grep -Eq '^turns skipped: fire [1-9][0-9]*, stores [1-9]' "$tmp/crowded.log" ||
    ! grep -Fqx 'cart | Cargo | 8 loads' "$tmp/crowded.log" ||
    ! grep -q '^turned about by hand: .*ground a cart does not go over for 0 s; drawn on along the path to where there was room [1-9]' "$tmp/crowded.log" ||
    [[ $(firsts crowded) != 1 || $(put crowded) != "$arrived" ]]; then
    echo "FAIL: the smaller load did not leave a clear turn and the same house delivery"; exit 1
fi
# Keep the full six-hour comparison too. Resuming after the first
# delivery must give the same second trip and final save.
run next "$BIN/colony_run" --seed 1 --load "$tmp/first.end.castle" \
    --days "$(awk 'BEGIN {printf "%.12f",120/1440}')" --no-cart-sixteen --save "$tmp/next.end.castle"
run six "$BIN/colony_run" --seed 1 --load "$tmp/$wheel.meal.castle" \
    --days "$(awk -v s="$((until_drop+120))" 'BEGIN {printf "%.12f",s/1440}')" \
    --no-cart-sixteen --cargo-stats --save "$tmp/six.end.castle"
check_freight 0 "$tmp/six.log"
cmp "$tmp/next.end.castle" "$tmp/six.end.castle"
if [[ $(firsts six) != 2 || $(put six) != "$arrived" ]]; then
    echo "FAIL: missing second departure or changed delivery after six hours"; exit 1
fi
echo "Stew reached the camp and fed the handler once. The eight-load cart cleared the remaining stacks."
