#!/bin/bash
# Use the standard settlement and its real stocks. Split the run while
# building the bench, carrying the ladle, framing the shed and thatching.
# The furniture check can run alongside the shed and room checks.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
live_pid=
trap 'if [[ -n $live_pid ]]; then wait "$live_pid" || :; fi; rm -rf "$tmp"' EXIT
export LC_ALL=C

# The earlier scenarios interrupt particular people at recorded seconds.
# Recreate the day-16 layout and old tool orders, including the fifth
# porter's request for a bucket. Keep the original walking times and
# the order in which the diggers opened the hillside. The west road's
# original log positions and basket trips set the day-16 stock and crew.
# For the live handoff only pin the approach to day 16. This puts the
# carpenter on the hill. Use current rules for every workshop order.
# Reproduce the early stable, cart turn and crew that gave Gilbert
# this plot. The old door steps also affect the order of occupation.
# Keep the old landing work on both sides of the timed reloads.
layout=(--no-work-crews --no-pastures --no-wall-joins --no-pen-banks --no-cart-tracks --no-whole-bushes
        --no-door-treads --no-landing-walls)
duties=("${layout[@]}" --no-task-tools --no-path-bends --no-door-first --no-timber-clearance --earth-loads)
opening=()
supply=(--no-workshop-supply)
if [[ ${1:-} == --supply-only ]]; then
    tools/kit_workshop.sh --live-only &
    live_pid=$!
    supply=()
elif [[ ${1:-} == --live-only ]]; then
    duties=()
    opening=("${layout[@]}" --no-night-rack --no-path-bends --no-timber-clearance --earth-loads)
    supply=(--timber-stats --duty-stats)
fi
if [[ ${1:-} == --timber-only ]]; then supply=(--timber-stats --yard-stats); fi

resume() {
    local name=$1 from=$2 seconds=$3 days
    shift 3
    if [[ ! $seconds =~ ^[0-9]+$ ]]; then
        echo "FAIL in $name, invalid interval of $seconds seconds from $from"
        exit 1
    fi
    days=$(awk -v seconds="$seconds" 'BEGIN {printf "%.12f", seconds / 1440}')
    "${BIN:-./bin}/colony_run" --seed 1 "${duties[@]}" --load "$tmp/$from.castle" --days "$days" \
        --workers "${workers:-2}" --hands-stats --tool-stats --save "$tmp/$name.castle" "${supply[@]}" "$@" \
        >"$tmp/$name.log" 2>&1 || { tail -12 "$tmp/$name.log"; exit 1; }
}

expect() {
    grep -Eq "$2" "$tmp/$1.log" || {
        echo "FAIL in $1, expected $2"
        tail -12 "$tmp/$1.log"
        exit 1
    }
}

tools/today_run.sh 16 "${duties[@]}" "${opening[@]}" --workers 2 --save "$tmp/start.castle" \
    >"$tmp/start.log" 2>&1 || { tail -12 "$tmp/start.log"; exit 1; }
next=0.016666666667  # one second into each branch, in game hours
orders=()
for i in 1 2 3 4; do orders+=(--later "$next" job "$i" Forester); done
for i in 10 11 12; do orders+=(--later "$next" job "$i" Porter); done

# Use the same day-16 save. Reserve Gilbert's street and follow the ladle
# through the doorway, to the rack, then into the second cook's hands.
home=(--later "$next" craft-quarter 1240 1045)
close=(--later "$next" no-craft-quarter 1240 1045)

# The first bulky order at a covered trestle earns a workroom. Check
# the indoor floor as well as the finished furniture. On a sloping
# street even a wall that merely slows a route would pass a reach test.
check_room() {
    local name=$1 house=$2
    expect "$name" "^room: house $house ENCLOSED rack 2 "
    expect "$name" "^room routes: house $house solid 3 bench FOUND rack FOUND bed FOUND street FOUND$"
}

if [[ ${1:-} == --live-only ]]; then
    # While the carpenter waits with an axe or empty hands, a carrier
    # can make the same round trip forever without paying for the bench.
    # Follow both the receiving worker and the timber at the workplace.
    resume street start 12800 "${home[@]}" --later "$next" job 1 Cook
    # After the scaffold work, several one-log deliveries go straight
    # into furniture before both shelves fill. Follow a full pair
    # through the carpenter's night off between withdrawals.
    finish=$((21*1440))
    resume slope start "$finish" --later "$next" housing-pull 1270 1050 1292 1072 2 \
        --later 0.033333333333 craft-quarter 1279 1063
    check_room street 3
    check_room slope 11
    expect street '^workshop: LADLE made 1, short 0$'
    # The straight workshop has no safe strip beside the wall. On the
    # turned plot keep the door, bed, indoor rack and new approach usable.
    expect street '^timber site: house 3 NO_SPACE$'
    expect slope '^timber site: house 11 LEFT_WALL COVERED logs '
    expect slope '^store routes: house 11 solid TRUE store FOUND bench FOUND$'
    expect slope '^bench: .* FRAME_STORE .* Gilbert SET_POST '
    expect slope '^bench: .* THATCH_STORE .* Gilbert LAY_THATCH '
    # A fast hand can complete a put-down between second boundaries.
    # Require actual contact on both shelves. The save below still
    # has to fall within a withdrawal on a whole second.
    for slot in 1 2; do
        expect slope "^rack log: .* ticks .* house 11 inside slot $slot put "
        expect slope "^rack log: .* ticks .* house 11 outside slot $slot put "
        expect slope "^rack log: .* ticks Gilbert house 11 outside slot $slot take "
    done
    # Follow two real withdrawals from one table order. Either lift
    # can fall between seconds. Save during a sampled lift in this
    # pair and check its slot and phase on both sides of the reload.
    awk -v mark="$tmp/withdrawal" '
        /^outshut:/ {
            if ($7 != last) {stages=stages " " $7; last=$7}
            if ($7 != "COVERED") next
            if ($9 > prev+1 || $9 < prev-1 || $15 != 2) bad=1
            if ($9 == 2 && $11 == "MAKE_TABLE" && !$13 && step!=1) {step=1; lift=""}
            if (step==1 && $9==1 && $13==0) step=2
            if (step==2 && $9==1 && $13==1) step=3
            if (step==3 && $9==0 && $13==1) step=4
            if (step==4 && $9==0 && $13==2) step=5
            prev=$9
        }
        /^rack log: .* s Gilbert house 11 outside slot [12] take / && step>=1 && step<=3 {
            lift=$3 " " $10 " " $12
        }
        /^bench: .* MAKE_TABLE staged 3 .* FIT_JOINT / && step==5 {
            made++
            if (lift && !saved++) print lift >mark
        }
        END {
            if (bad || !made || stages != " PLANNED FRAME_LOG FRAMED ROOF_STRAW COVERED") {
                print "FAIL: hillside store", stages, "withdrawal step", step+0, "table strokes", made+0
                exit 1
            }
        }
    ' "$tmp/slope.log"
    for name in street slope; do
        awk '
            /^holding:/ && $5 == "RETURNED" && $6 == "AXE" {axe[$4]=1}
            /^holding:/ && $5 == "TOOK" && $6 == "BUILDERS_ROLL" && axe[$4] {changed[$4]=1}
            /^duty: .*waiting for a log from the stockyard/ {
                if ($7 != "BUILDERS_ROLL" || $9 != "BUILDERS_ROLL") {print $0; bad=1}
                if (changed[$5]) exchanged++
            }
            /^bench: .* WORKBENCH staged / {
                if ($6 != count && $6 != count+1) bad=1
                count=$6
            }
            /^bench: .* WORKBENCH staged 4 .* FIT_JOINT / {built++}
            END {
                if (bad || count!=4 || !built || !exchanged) {
                    print "FAIL:", FILENAME, "bench logs, blows, equipped waits", count+0, built+0, exchanged+0
                    exit 1
                }
            }
        ' "$tmp/$name.log"
    done
    # Reload while waiting on the hillside before the first hand delivery.
    at=$(awk '/^duty: .* STANDING waiting for a log from the stockyard for the workbench$/ {print $2; exit}' "$tmp/slope.log")
    [[ -n $at ]] || { echo "FAIL: no handoff at the hillside workbench"; exit 1; }
    resume waiting start "$at" --later "$next" housing-pull 1270 1050 1292 1072 2 \
        --later 0.033333333333 craft-quarter 1279 1063
    roof=$(awk '/^bench: .* THATCH_STORE .* LAY_THATCH / {print $2+2; exit}' "$tmp/slope.log")
    workers=1 resume paid waiting "$((roof-at))"
    expect paid '^timber site: house 11 LEFT_WALL ROOF_STRAW logs 0 '
    [[ -s $tmp/withdrawal ]] || { echo "FAIL: no save point during either table withdrawal"; exit 1; }
    read -r lift slot phase <"$tmp/withdrawal"
    workers=1 resume lifting paid "$((lift-roof))"
    expect lifting "^rack log: $((lift-roof)) s Gilbert house 11 outside slot $slot take $phase$"
    workers=1 resume supplied lifting "$((finish-lift))"
    expect supplied "^rack log: 0 s Gilbert house 11 outside slot $slot take $phase$"
    cmp "$tmp/slope.castle" "$tmp/supplied.castle"
    echo "Four logs built each bench. The hillside store supplied a table. Handoff, roofing and pickup reloads matched."
    exit 0
fi

if [[ ${1:-} == --timber-only ]]; then
    # Raise the reserve while thatching. Observe the same order on the
    # house, the Stores tab and the working forest. No stock is injected.
    opening=("${home[@]}" --later 8 wood-reserve 80)
    resume wait start 600 "${opening[@]}"
    for panel in shop forest stores; do
        expect wait "^$panel [|] Waiting [|] Trestle table needs 3 logs$"
        expect wait "^$panel [|] In stores [|] 42 free, 43 logs short$"
        expect wait "^$panel [|] Set aside [|] 2 camp, 80 reserve$"
    done
    expect wait '^stores [|]   asked by [|] the camp 2 a day; workshop 3 once; you 80$'
    expect wait '^shop [|] Lumber yard 6 [|] 2 cutting, 1 inbound$'
    expect wait '^forest [|] Timber [|] 33 logs, 0 claimed$'
    expect wait '^forest [|] All stores [|] 43 of 87 logs wanted$'
    echo 'The house, stores and lumber yard agree on the first table and the protected reserve.'

    resume fitting wait 120
    expect fitting '^shop [|] First [|] .* at the storehouse$'
    expect fitting '^shop [|] Waiting [|] Trestle table needs 3 logs$'
    resume haul wait 888
    expect haul '^shop [|] In stores [|] 83 free, 2 logs short$'
    expect haul '^shop [|] Logging [|] logs awaiting pickup$'
    expect haul '^request: 888 s .* have 93 low 85 high 87 asked FALSE lying 9 '
    echo 'An intervening fitting and a backlog of felled logs explain different waits.'

    resume run start 2880 "${opening[@]}"
    expect run '^yard as loaded: zone 6, .* 26 logs on them; .* 4 logs burnt;'
    expect run '^yard at the end: zone 6, .* 66 logs on them; .* 5 logs burnt;'
    expect run '^bench: .* MAKE_TABLE staged 3 .* FIT_JOINT '
    expect run '^table: .*table FOUND bed FOUND street FOUND$'
    awk '/^request: / && $4 == "MAKE_TABLE" {
             if ($5 == "SHORT_STOCK") {
                 if ($9 != $7 + $13 + $15 + $17 - $11 || $19 != $7) bad=1
                 if ($27 == "TRUE" && $35 > 0 && $37 > 0) cutting=1
                 if ($27 == "FALSE" && $29 > 0) hauling=1
             }
             if ($5 == "NO_HOLD" && !open++) {
                 if ($11 != $7 + $13 + $15 + $17 || !cutting || !hauling) bad=1
             }
             if ($7 == $19) seen[$7]=1
         }
         END {if (bad || !open || !seen[3] || !seen[2] || !seen[1] || !seen[0]) exit 1}' "$tmp/run.log"
    workers=1 resume resumed wait 2280
    cmp "$tmp/resumed.castle" "$tmp/run.castle"
    echo 'The yard supplied its fire and replenished stock. All three deliveries and the completed table survived replay.'

    resume release wait 30 --later "$next" wood-reserve 20
    expect release '^timber: .* COLLECTING_LOG MAKE_TABLE '
    resume cancel wait 30 "${close[@]}"
    expect cancel '^request: 30 s NO_PROJECT .* reserve 80 workshop 0 .* low 82 high 84 '
    resume mixed wait 30 --later "$next" no-lumber-yard 1140 1035.5
    expect mixed '^shop [|] Forest [|] nearby woods, no open yard$'
    resume idle wait 200 --later "$next" job 5 Gatherer --later "$next" job 6 Gatherer --later "$next" job 7 Gatherer
    expect idle '^stores [|] Logging [|] no woodcutters$'
    echo 'Changing the reserve, closing the quarter, clearing the designation and losing the cutters all update the order.'
    exit 0
fi

if [[ ${1:-} == --supply-only ]]; then
    # Start from the ordinary party. On the level street the second
    # cook needs a ladle before the carpenter can finish his shed.
    resume flat start 3500 "${home[@]}" --later "$next" job 1 Cook
    expect flat '^timber: .* STAGING_LOG CARVE_LADLE house 3 .* logs 1 clear TRUE$'
    expect flat '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL '
    expect flat '^workshop: LADLE made 1, short 0$'
    expect flat '^timber: .* STAGING_LOG MAKE_TABLE house 3 .* 18.00 logs 1 clear TRUE$'
    expect flat '^timber: .* STAGING_LOG STOCK_RACK house 3 .* logs 1 clear TRUE$'
    check_room flat 3
    echo "Both loads reached the indoor bench. The covered trestle and two-log rack took deliveries too."

    # Odo sets the first table's last log down between seconds. Reload
    # across that transfer and again during Alan's next full set-down.
    resume first start 12063 --later "$next" housing-pull 1270 1050 1292 1072 2 \
        --later 0.033333333333 craft-quarter 1279 1063
    expect first '^timber: 12063 s CARRYING_LOG MAKE_TABLE house 11 hand 8 Odo .* logs 1$'
    expect first '^table stock: house 11 logs 2$'
    resume hillside first 2674
    expect hillside '^bench: 1 s MAKE_TABLE staged 3 '
    expect hillside '^timber: .* STAGING_LOG STOCK_RACK house 11 .* logs 1 clear TRUE$'
    expect hillside '^timber: 2674 s STAGING_LOG MAKE_TABLE house 11 hand 9 Alan .* 24.25 logs 1 clear TRUE$'
    expect hillside '^table stock: house 11 logs 2$'
    resume furnished hillside 26663
    expect furnished '^timber: 0 s STAGING_LOG MAKE_TABLE house 11 hand 9 Alan .* 24.25 logs 1 clear TRUE$'
    expect furnished '^bench: 1 s MAKE_TABLE staged 3 '
    check_room furnished 11
    expect furnished '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
    test "$(grep -c '^table: .*table FOUND bed FOUND street FOUND$' "$tmp/furnished.log")" -eq 10
    test "$(grep -c '^stool: ' "$tmp/furnished.log")" -eq 10
    test "$(grep -c '^shelf: .*street FOUND$' "$tmp/furnished.log")" -eq 7
    echo "Ten homes received tables and stools, seven received bedside shelves and the street stayed open."

    # Order after the morning rounds so both the lift and the set-down
    # of the first log are visible at whole-second save points.
    keep=(--later 7.25 spare-furniture)
    workers=1 resume reserve furnished 3800 "${keep[@]}"
    for p in MAKE_TABLE MAKE_STOOL MAKE_SHELVES; do
        expect reserve "^joinery: 3800 s $p STORED 4 hand 0$"
    done
    # Count trips in the per-second trace. The pickup and set-down
    # themselves sometimes last less than a sample interval.
    awk '/^timber: / {
             if (($4 == "CARRYING_LOG" || $4 == "STAGING_LOG") != ($16 == 1)) exit 1
             if ($4 == "CARRYING_LOG" && last+1 != $2) loads[$5]++
             if ($4 == "CARRYING_LOG") last=$2
         }
         END {if (loads["MAKE_TABLE"] != 3 || loads["MAKE_STOOL"] != 1 || loads["MAKE_SHELVES"] != 2) exit 1}' \
        "$tmp/reserve.log"
    if grep -E '^shed occupied:|^timber: .*clear FALSE$' "$tmp"/{flat,first,hillside,furnished,reserve}.log; then
        echo "FAIL a carrier crossed the trestle during joinery or occupied the carpenter's stance"
        exit 1
    fi
    resume claim furnished 439 "${keep[@]}"
    resume lift claim 11
    resume road lift 17
    resume drop road 36
    resume stocked drop 3297
    expect claim '^timber: 439 s COLLECTING_LOG MAKE_TABLE house 11 hand 9 Alan .* logs 0$'
    expect lift '^timber: 11 s LIFTING_LOG MAKE_TABLE house 11 hand 9 Alan .* logs 0$'
    expect road '^timber: 17 s CARRYING_LOG MAKE_TABLE house 11 hand 9 Alan .* logs 1$'
    expect drop '^timber: 36 s STAGING_LOG MAKE_TABLE house 11 hand 9 Alan .* logs 1 clear TRUE$'
    cmp "$tmp/reserve.castle" "$tmp/stocked.castle"
    echo "Six logs paid for three spares. Saves during reservation, pickup, transit and set-down matched the straight run."

    # A claim stays in the cell. After a lift the actual log must go back.
    resume release claim 520 --later "$next" job 9 Gatherer
    expect release '^timber: .* CARRYING_LOG MAKE_TABLE house 11 hand 8 Odo '
    if grep -q '^timber: [1-9].*hand 9 ' "$tmp/release.log"; then exit 1; fi
    resume relief road 700 --later "$next" job 9 Gatherer --watch 9 1 45
    expect relief '^bench: .* MAKE_TABLE staged 3 .* Gilbert FIT_JOINT '
    resume cancel road 100 --later "$next" no-spare-furniture --watch 9 1 45
    resume shut road 100 --later "$next" no-craft-quarter 1279 1063 --watch 9 1 45
    for name in relief cancel shut; do
        expect "$name" '^watch: 1 s Alan .*carrying a log to the stockpile'
        expect "$name" '^watch: .* Alan .*stacking a log'
    done
    for name in cancel shut; do
        expect "$name" '^workshop: bench .* staged 0, order NO_PROJECT$'
        if grep -q '^table stock:' "$tmp/$name.log"; then exit 1; fi
    done
    resume urgent road 2400 --later "$next" job 1 Cook --watch 9 1 45
    expect urgent '^watch: .* Alan .*stacking a log'
    expect urgent '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL .* rack 0$'
    if grep -q '^timber: .* CARVE_LADLE ' "$tmp/urgent.log"; then exit 1; fi
    expect urgent '^timber: .* STAGING_LOG STOCK_RACK house 11 '
    expect urgent '^bench: .* MAKE_TABLE staged 3 .* Gilbert FIT_JOINT .* rack 2 '
    echo "The urgent ladle took both local blanks. The rack refilled before the table resumed."

    resume substitute road 600 --later "$next" job 5 Gatherer
    expect substitute '^timber: .* STAGING_LOG MAKE_TABLE house 11 hand 9 Alan '
    expect substitute '^bench: .* MAKE_TABLE staged 3 .* Isabel FIT_JOINT '
    resume alone furnished 1100 --later "$next" spare-furniture --later "$next" job 8 Gatherer --later "$next" job 9 Gatherer \
        --watch 5 1 750
    if grep -q '^timber:' "$tmp/alone.log"; then exit 1; fi
    expect alone '^watch: .* Gilbert .*fetching a log for the trestle table'
    expect alone '^bench: .* MAKE_TABLE staged 3 .* Gilbert FIT_JOINT '
    wait "$live_pid"
    live_pid=
    echo "Reassignment released the claim or returned the log. A replacement maker and a carpenter working alone both finished."
    exit 0
fi

workrooms() {
    local joint split
    local cooks=(--later "$next" job 1 Cook --later "$next" job 2 Cook)
    expect croft '^room: house 3 OPEN_SHOP rack 0 '
    expect outside '^bench: .* CARVE_ROLL .* room REQUESTED rack 0 '
    resume enclosed outside 2100
    expect enclosed '^bench: .* RAISE_SCREEN .* Gilbert SET_POST .* room SCREEN_LOG '
    expect enclosed '^bench: .* FRAME_PASSAGE .* Gilbert FIT_JOINT .* room PASSAGE_LOG '
    expect enclosed '^bench: .* FIT_LOG_RACK .* Gilbert FIT_JOINT .* room RACK_LOG '
    expect enclosed '^bench: .* HANG_SHUTTERS .* Gilbert FIT_JOINT .* room SHUTTER_LOG '
    expect enclosed '^croft: house 3 zone 4 STANDING resident 5 bench TRUE active TRUE at 1249.88 1045.40 18.00$'
    check_room enclosed 3

    joint=$(awk '/ Gilbert FIT_JOINT .* room PASSAGE_LOG / {print $2 + 2; exit}' "$tmp/enclosed.log")
    resume doorway outside "$joint"
    resume fitted doorway "$((2100 - joint))"
    cmp "$tmp/enclosed.castle" "$tmp/fitted.castle"
    resume substitute doorway 1700 --later "$next" job 5 Gatherer
    expect substitute '^bench: .* FRAME_PASSAGE .* Isabel FIT_JOINT .* room PASSAGE_LOG '
    check_room substitute 3
    resume pause doorway 40 "${close[@]}"
    expect pause '^room: house 3 PASSAGE_LOG rack 0 '
    resume restart pause 1750 "${home[@]}"
    check_room restart 3
    echo "Gilbert and Isabel can finish the same paid doorway. Closing the quarter saved its log."

    # Force one more ladle. Split between the rack and the indoor bench.
    resume ladle enclosed 1400 "${cooks[@]}"
    expect ladle '^bench: .* CARVE_LADLE staged 1 .* room ENCLOSED rack 1$'
    expect ladle '^bench: .* CARVE_LADLE staged 1 .* room ENCLOSED rack 0$'
    expect ladle '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL .* room ENCLOSED rack 0$'
    expect ladle '^workshop: LADLE made 2, short 0$'
    check_room ladle 3
    split=$(awk '/ CARVE_LADLE staged 1 .* room ENCLOSED rack 0$/ {print $2; exit}' "$tmp/ladle.log")
    resume transfer enclosed "$split" "${cooks[@]}"
    resume indoor transfer "$((1400 - split))"
    cmp "$tmp/ladle.castle" "$tmp/indoor.castle"

    resume bucket enclosed 1400 --later "$next" job 2 Porter
    expect bucket '^bench: .* MAKE_BUCKET staged 2 .* shed COVERED Gilbert SEAT_STAVES .* room ENCLOSED rack 0 '
    expect bucket '^workshop: BUCKET made 2, short 0$'
    check_room bucket 3
    echo "Both benches drew from the room. Reloads matched and two fresh logs reached the rack."

    # The hill shop also holds boards for the first hovel. Let both
    # reserve logs reach its new rack before asking for another tool.
    resume hillroom hillside 3900 "${orders[@]}"
    expect hillroom '^croft: house 11 zone 3 STANDING resident 7 bench TRUE active TRUE '
    check_room hillroom 11
    resume hill_ladle hillroom 1900 "${cooks[@]}"
    expect hill_ladle '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL .* room ENCLOSED rack 0$'
    check_room hill_ladle 11
    echo "Both partitions and the rack blocked feet on the slope. Joan kept a route to bed."
}

# The hillside quarter serves the whole street before it starts
# supplying individual beds. Share this opening with the meal check.
hill_street() {
    resume slope start 12200 "$@" --later "$next" housing-pull 1270 1050 1292 1072 2 \
        --later 0.033333333333 craft-quarter 1279 1063
    # A stockhand now fits each load to a single barrel. On the resulting
    # schedule Roger eats at the last table at 19801 s. Leave all ten
    # households fed and the first shelf ordered, before either log arrives.
    resume ten slope 19853
    expect ten '^workshop: bench TRUE, staged 0, order MAKE_SHELVES$'
}

check_band() {
    local log
    for log in "$tmp"/*.log; do
        awk '/^colony:/ {living=$6} /starving|has died/ {bad=1}
             END {exit !(living==13 && !bad)}' "$log" || {
            echo "FAIL in ${log##*/}, expected thirteen living and no starvation"
            exit 1
        }
    done
}

check_pause() {
    local event=$1 second=$2 after=$3 before=$4
    if [[ ! $second =~ ^[1-9][0-9]*$ ]] || (( second <= after || second >= before )); then
        echo "FAIL $event at ${second:-?} s, expected after $after and before $before"
        exit 1
    fi
}

# Both hillside schedules must furnish the camp home from a single
# reserve. Odo starts the table on both. The last two pieces have
# different carriers, and the morning supply rounds differ too.
camp_furniture() {
    local from=$1 finish=$2 hand=$3 relief=$4 stowing lifting claim_at setting p
    local through=$finish pickup
    local -a keep=(--later "$next" spare-furniture)
    local -a camp=(--later "$next" no-spare-furniture --later 0.033333333333 housing-pull 1134 1022 1134 1052 2)
    expect "$from" '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
    if grep -q '^joinery:' "$tmp/$from.log"; then
        echo "FAIL spare furniture was made without an order"
        exit 1
    fi

    # Allow one spare of each, then interrupt the delivery as the hand
    # lowers the stool. The next shift must not order a duplicate.
    workers=1 resume full "$from" 5400 "${keep[@]}"
    for p in MAKE_TABLE MAKE_STOOL MAKE_SHELVES; do
        expect full "^joinery: 5400 s $p STORED 4 hand 0$"
        expect full "^joinery: .* $p INCOMING 4 hand [1-9]"
    done
    expect full '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
    stowing=$(awk '/^seating: .* STOWING / {print $2; exit}' "$tmp/full.log")
    check_pause "storing the stool" "$stowing" 0 5400
    resume stow "$from" "$stowing" "${keep[@]}"
    expect stow "^seating: $stowing s STOWING .* hand $hand home 0 "
    resume stocked stow "$((5400 - stowing))"
    expect stocked "^seating: 0 s STOWING .* hand $hand home 0 "
    cmp "$tmp/full.castle" "$tmp/stocked.castle"
    echo "Three pieces reached the storehouse once each. Reloading during put-away matched."

    # The first new camp home takes a table and stool, then a shelf for
    # its cook. Restart mid-lift. With replenishment off, each piece
    # must come from the original reserve and leave its slot empty.
    workers=1 resume direct full "$finish" "${camp[@]}"
    lifting=$(awk '/^furniture: .* LIFTING_TABLE / {print $2; exit}' "$tmp/direct.log")
    check_pause "lifting the table" "$lifting" 7 "$finish"
    claim_at=$((lifting - 7))
    resume claim full "$claim_at" "${camp[@]}"
    expect claim "^joinery: $claim_at s MAKE_TABLE RESERVED 4 hand 8$"
    resume lift claim 7
    expect lift '^furniture: 7 s LIFTING_TABLE from 0 hand 8 home 0 '
    resume moved lift "$((finish - lifting))"
    expect moved '^furniture: 0 s LIFTING_TABLE from 0 hand 8 home 0 '
    cmp "$tmp/direct.castle" "$tmp/moved.castle"
    expect direct '^table: house 13 owner 3 .* table FOUND bed FOUND street FOUND bunk FOUND$'
    expect direct '^stool: house 13 '
    expect direct '^shelf: house 13 second TRUE owner 13 .* street FOUND$'
    expect direct '^furniture: .* CARRYING_TABLE from 0 hand 8 home 13 '
    expect direct "^joinery: .* MAKE_STOOL RESERVED 4 hand $hand$"
    expect direct "^seating: .* CARRYING_TABLE from 0 hand $hand home 13 "
    # The shelf is still on the rack as the stool goes under the
    # table. That same hand claims the shelf on the next sample.
    setting=$(awk '/^seating: .* SETTING_TABLE / {last=$2} END {print last}' "$tmp/direct.log")
    check_pause "fitting the stool" "$setting" "$lifting" "$((finish - 1))"
    expect direct "^seating: $setting s SETTING_TABLE from 0 hand $hand home 13 "
    expect direct "^joinery: $setting s MAKE_SHELVES STORED 4 hand 0$"
    test "$(grep -c "^joinery: $setting " "$tmp/direct.log")" -eq 1
    expect direct "^joinery: $((setting + 1)) s MAKE_SHELVES RESERVED 4 hand $hand$"
    expect direct "^shelving: .* CARRYING_TABLE from 0 hand $hand home 13 "
    # Today's bank leaves time for a second household to move in.
    # Nothing new may be ordered until the last reserve piece is fitted.
    # The earlier run has no second order during the entire check.
    if [[ $from == night ]]; then
        through=$(awk '/^shelving: .* SETTING_TABLE / {last=$2} END {print last}' "$tmp/direct.log")
        check_pause "fitting the shelf" "$through" "$setting" "$finish"
        expect direct "^shelving: $through s SETTING_TABLE from 0 hand 9 home 13 "
    fi
    if ! awk -v last="$through" '
        /^bench: .* MAKE_(TABLE|STOOL|SHELVES) / && ($2<=last || $4!="MAKE_TABLE") {exit 1}
        /^joinery:/ && ($2>=last || $5=="INCOMING") {exit 1}
    ' "$tmp/direct.log"; then
        echo "FAIL the camp order left a spare or bought a replacement"
        exit 1
    fi
    echo "The new camp home took all three pieces from stock. Reloading during pickup matched."

    if [[ $from == night ]]; then
        # Account for the next table. Two paid logs wait for the third
        # at the workshop. Alan must take the table to the other door.
        expect direct '^housing: 12 standing, 0 being built, 0 without a home,'
        expect direct "^bench: $((through + 1)) s MAKE_TABLE staged 0 "
        expect direct '^table stock: house 11 logs 2$'
        resume second direct 1440
        expect second '^bench: .* MAKE_TABLE staged 3 .* Gilbert FIT_JOINT '
        expect second '^furniture: .* PACKED from 11 hand 0 home 0 '
        expect second '^furniture: .* CARRYING_TABLE from 0 hand 9 home 12 '
        expect second '^table: house 12 owner 12 .* table FOUND bed FOUND street FOUND$'
        expect second '^table: house 13 owner 3 .* table FOUND bed FOUND street FOUND bunk FOUND$'
        if grep -q '^joinery:' "$tmp/second.log"; then
            echo "FAIL a reserve piece returned to the rack"
            exit 1
        fi
        echo "The carpenter's next table went to the other camp house."
    fi

    # A change of carrier before pickup releases the stock in place.
    resume handover claim "$relief" --later "$next" job 8 Gatherer
    expect handover '^joinery: 1 s MAKE_TABLE STORED 4 hand 0$'
    # Alan can lift between samples. The preceding sample must still
    # have his reservation on the same rack.
    pickup=$(awk '/^furniture: .* CARRYING_TABLE / {print $2; exit}' "$tmp/handover.log")
    check_pause "Alan collecting the table" "$pickup" 2 "$relief"
    expect handover "^joinery: $((pickup - 1)) s MAKE_TABLE RESERVED 4 hand 9$"
    if [[ $from == furnished ]]; then
        expect handover "^furniture: $((pickup - 1)) s LIFTING_TABLE from 0 hand 9 home 0 "
    fi
    expect handover "^furniture: $pickup s CARRYING_TABLE from 0 hand 9 home 13 "
    expect handover '^furniture: .* SETTING_TABLE from 0 hand 9 home 13 '
    expect handover '^table: house 13 '
    echo "Odo released his reservation. Alan collected the same table."
}

if [[ ${1:-} == --furniture-only ]]; then
    # The older cut at the top of the bank leaves Cedric free to
    # carry his own shelf when the yard closes. With today's cut Alan
    # takes it first. Keep the former cut only while digging this street.
    hill_street --no-site-crown
    resume furnished ten 7887
    camp_furniture furnished 5900 8 770
    stop=(--later "$next" no-spare-furniture)

    # Cedric has tools only while he is a porter. Withdrawing the job
    # after the lift leaves one loose shelf. Cedric's request stands
    # until he hands back his last tool during Odo's approach.
    job=("${stop[@]}" --later 0.033333333333 job 2 Porter)
    resume served full 300 "${job[@]}"
    expect served '^shelf: house 2 second FALSE owner 2 .* street FOUND$'
    resume lost full 96 "${job[@]}" --later 1.583333333333 job 2 Gatherer
    expect lost '^joinery: .* MAKE_SHELVES RESERVED 4 hand 2$'
    expect lost '^shelving: .* CARRYING_TABLE from 0 hand 2 home 2 '
    expect lost '^shelving: 96 s PACKED from 0 hand 0 home 2 '
    resume recovered lost 840
    expect recovered '^recipient: 0 s house 2 Tool shelf awaiting pickup$'
    expect recovered '^shelving: .* COLLECTING from 0 hand 8 home 2 '
    expect recovered '^exchange: .* Cedric RETURN_TOOL BUCKET$'
    expect recovered '^exchange: .* Cedric RETURN_TOOL PICKAXE$'
    expect recovered '^shelving: .* COLLECTING from 0 hand 8 home 0 '
    expect recovered '^joinery: .* MAKE_SHELVES INCOMING 4 hand 8$'
    expect recovered '^joinery: 840 s MAKE_SHELVES STORED 4 hand 0$'
    test "$(grep -c '^joinery: 840 ' "$tmp/recovered.log")" -eq 3
    if grep -Eq '^shelf: house 2 |^bench: .* MAKE_SHELVES' "$tmp/recovered.log"; then
        echo "FAIL the unclaimed shelf was installed or replaced"
        exit 1
    fi
    echo "A job change after pickup left a single shelf. Odo recovered it without another timber order."

    # Move the yard with three pieces in store. The two still on the
    # old rack must survive the first trip and the later house renumbering.
    resume spare_yard full 17940 --later "$next" stockyard-box 1201 1030.5 4
    resume crossing spare_yard 1613 --later 1 remove-stockpile 2
    expect crossing '^joinery: 1613 s MAKE_TABLE INCOMING 12 hand 9$'
    expect crossing '^joinery: 1613 s MAKE_STOOL STORED 4 hand 0$'
    expect crossing '^joinery: 1613 s MAKE_SHELVES STORED 4 hand 0$'
    workers=1 resume relocated crossing 12447 --store-stats
    expect relocated '^a stockyard replaced: in use zone 8 .*ordered removed: none;'
    for p in MAKE_TABLE MAKE_STOOL MAKE_SHELVES; do
        expect relocated "^joinery: 12447 s $p STORED 11 hand 0$"
    done
    echo "All three pieces reached the replacement yard before the old storehouse came down."

    # Change stockyards while Cedric carries a shelf. Use the current
    # tool and routing rules from the moment he puts it down.
    resume released spare_yard 166 "${stop[@]}" --later 2 job 2 Porter \
        --later 2.733333333333 remove-stockpile 2 --later 2.766666666667 job 2 Gatherer
    expect released '^shelving: 164 s CARRYING_TABLE from 0 hand 2 home 2 '
    expect released '^shelving: 166 s PACKED from 0 hand 0 home 2 '
    duties=()
    supply=(--duty-stats)
    resume aside released 2200 &
    aside=$!
    resume out released 34
    expect out '^duty: .* Odo want EMPTY holding EMPTY claim EMPTY WALKING carrying the tool shelf clear'
    expect out '^recipient: 34 s storehouse 12 Tool shelf being moved by Odo$'
    resume lowering out 4
    expect lowering '^shelving: 4 s STOWING from 0 hand 8 home 0 '
    resume verge lowering 26
    expect verge '^recipient: 26 s storehouse 12 Tool shelf awaiting pickup$'
    resume stored verge 2136
    wait "$aside"
    cmp "$tmp/aside.castle" "$tmp/stored.castle"
    # Verify the shelf actually left the doorway and Alan came back
    # to the same spot after the new rack was fitted.
    awk '
        /^shelving: 0 s PACKED/ {x=$12; y=$13}
        /^shelving: .* PACKED/ && ($12-x)^2+($13-y)^2>16 {px=$12; py=$13; moved=1}
        /^shelving: .* LIFTING_TABLE/ && $8==9 && moved && ($12-px)^2+($13-py)^2<0.10 {lift=1}
        /^joinery: 2200 s MAKE_SHELVES STORED 12 hand 0$/ {stored++}
        /^bench: .* MAKE_SHELVES/ {duplicate++}
        END {exit !(lift && stored==1 && !duplicate)}
    ' "$tmp/aside.log"
    check_band
    echo "Odo carried the unclaimed shelf clear. Alan recovered it for the new rack."
    exit 0
fi

if [[ ${1:-} == --shelves-only ]]; then
    hill_street
    # Compare a single-worker run with a two-worker replay interrupted
    # during joinery, delivery, installation and both bedside reaches.
    workers=1 resume night ten 7887
    expect night '^bench: .* MAKE_SHELVES staged 2 .* Gilbert FIT_JOINT '
    expect night '^shelving: .* PACKED from 11 hand 0 home 0 '
    expect night '^shelving: .* SETTING_TABLE .* home 3 '
    expect night '^hands: .* FIT_SHELF .* TOOL_SHELF$'
    expect night '^shelf: house 11 second FALSE owner 7 turned TRUE .* street FOUND$'
    expect night '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
    test "$(grep -c '^shelf: ' "$tmp/night.log")" -eq 7
    test "$(grep -c '^shelf: .* street FOUND$' "$tmp/night.log")" -eq 7
    test "$(grep -c '^stored: .* SLEEPING$' "$tmp/night.log")" -eq 12
    for tool in AXE BUILDERS_ROLL BOW BUCKET PICKAXE; do
        expect night "^hands: .* HANG_TOOL .* $tool$"
        expect night "^hands: .* UNHOOK_TOOL .* $tool$"
    done
    expect night '^stored: house 11 Joan AXE '
    resume cut ten 224
    expect cut '^workshop: bench TRUE, staged 2, order MAKE_SHELVES$'
    resume carry cut 80
    expect carry '^shelving: 80 s CARRYING_TABLE from 0 hand 9 home 3 '
    resume fitting carry 24
    expect fitting '^shelving: 24 s SETTING_TABLE .* home 3 '
    # Gilbert puts away the axe first. Pause as he reaches for the
    # roll, with the axe on its hook, then during the reverse visit.
    # Keep the sleep checkpoint at 699 for Isabel's overnight order.
    hang_at=$(awk '/^hands: .* Gilbert HANG_TOOL .* BUILDERS_ROLL$/ {print $2; exit}' "$tmp/night.log")
    wake_at=$(awk '/^hands: .* Gilbert UNHOOK_TOOL .* BUILDERS_ROLL$/ {print $2; exit}' "$tmp/night.log")
    check_pause "hanging the roll" "$hang_at" 328 699
    check_pause "unhooking the roll" "$wake_at" 699 7887
    resume hang fitting "$((hang_at - 328))"
    expect hang "^hands: $((hang_at - 328)) s Gilbert HANG_TOOL .* BUILDERS_ROLL$"
    expect hang '^stored: house 3 Gilbert AXE uses 14 PUTTING_DOWN$'
    resume sleep hang "$((699 - hang_at))"
    expect sleep '^stored: house 3 Gilbert AXE uses 14 SLEEPING$'
    expect sleep '^stored: house 3 Gilbert BUILDERS_ROLL uses 923 SLEEPING$'
    resume wake sleep "$((wake_at - 699))"
    expect wake "^hands: $((wake_at - 699)) s Gilbert UNHOOK_TOOL .* BUILDERS_ROLL$"
    expect wake '^stored: house 3 Gilbert BUILDERS_ROLL uses 923 PUTTING_DOWN$'
    resume morning wake "$((7887 - wake_at))"
    cmp "$tmp/night.castle" "$tmp/morning.castle"
    echo "Seven households stored their issued gear. The turned street and interrupted replay matched."

    resume dropped carry 160 --later "$next" job 9 Gatherer
    expect dropped '^shelving: .* PACKED from 0 hand 0 home 3 '
    expect dropped '^recipient: .* house 3 Tool shelf awaiting pickup$'
    expect dropped '^shelving: .* CARRYING_TABLE from 0 hand 8 home 3 '
    test "$(grep -c '^shelf: ' "$tmp/dropped.log")" -eq 1
    echo "A second stockhand recovered and fitted the dropped shelf."

    # Isabel's shelf comes on the second day. Change her job a day and
    # one second after Gilbert's first sleep, with both worn tools put away.
    resume change sleep 3040 --later 24.016666666667 job 6 Cook
    for tool in AXE BUILDERS_ROLL; do
        expect change "^hands: .* Isabel HANG_TOOL .* $tool$"
        expect change "^hands: .* Isabel UNHOOK_TOOL .* $tool$"
        expect change "^exchange: .* Isabel RETURN_TOOL $tool$"
    done
    expect change '^kit: AXE .* rack 0 39,'
    expect change '^kit: BUILDERS_ROLL .* rack 0 0 0 1577,'
    # Isabel first hangs the ladle unused. Follow the same tool
    # through its first full day in the new job and back to bed.
    expect change '^exchange: .* Isabel RECEIVE_TOOL LADLE$'
    expect change '^stored: house 5 Isabel LADLE uses 0 SLEEPING$'
    resume cook change 1440
    expect cook '^hands: .* Isabel UNHOOK_TOOL .* LADLE$'
    expect cook '^hands: .* Isabel STIR_POT .* LADLE$'
    expect cook '^hands: .* Isabel HANG_TOOL .* LADLE$'
    expect cook '^stored: house 5 Isabel LADLE uses [1-9][0-9]* SLEEPING$'
    echo "After an overnight job change Isabel returned both worn tools and hung up her new ladle."

    # Keep today's cut too. Alan sleeps between Odo's table and
    # his own trip with the stool. Follow another day after 5900 s
    # and give the relief hand one morning to fetch food and the table.
    camp_furniture night "$((5900 + 1440))" 9 1440

    # The second resident starts without a tool. The new cook shares
    # the table with Joan but needs another shelf beside the other bed.
    resume lodge start 21000 --later "$next" housing-pull 1134 1022 1134 1052 2 \
        --later 0.033333333333 craft-quarter 1240 1045
    test "$(grep -c '^shelf: house 11 ' "$tmp/lodge.log")" -eq 1
    resume other lodge 920 --later "$next" job 3 Cook
    expect other '^shelving: 920 s CARRYING_TABLE .* home 11 '
    resume both other 780
    expect both '^shelf: house 11 second FALSE owner 7 .* street FOUND$'
    expect both '^shelf: house 11 second TRUE owner 3 .* street FOUND$'
    expect both '^stored: house 11 Joan AXE .* SLEEPING$'
    expect both '^stored: house 11 Alys LADLE .* SLEEPING$'
    check_band
    echo "The two camp beds kept separate tools, including a delivery resumed on its way to the second bed."
    exit 0
fi

resume croft start 1000 "${home[@]}" --later "$next" job 1 Cook
if [[ ${1:-} == --tables-only ]]; then
    # No forced tool shortage from here. The first covered shed serves
    # the dwellings automatically and that first table earns the room.
    resume street croft 2300
    expect street '^bench: .* MAKE_TABLE staged 3 .* shed COVERED Gilbert FIT_JOINT '
    expect street '^furniture: .* PACKED from 3 hand 0 home 0 '
    expect street '^furniture: .* SETTING_TABLE .* home 2 '
    expect street '^room: house 3 ENCLOSED '
    safe='solid TRUE table FOUND bed FOUND street FOUND$'
    expect street "^table: house 2 owner 2 .* $safe"
    joint=$(awk '/ MAKE_TABLE staged 3 .* Gilbert FIT_JOINT / {print $2 + 4; exit}' "$tmp/street.log")
    packed=$(awk '/^furniture: .* PACKED from 3 / {print $2 + 2; exit}' "$tmp/street.log")
    carry=$(awk '/^furniture: .* CARRYING_TABLE / {print $2 + 2; exit}' "$tmp/street.log")
    hand=$(awk '/^furniture: .* CARRYING_TABLE / {print $8; exit}' "$tmp/street.log")
    setting=$(awk '/^furniture: .* SETTING_TABLE / {print $2; exit}' "$tmp/street.log")
    resume paid croft "$joint"
    resume bound paid "$((packed - joint))"
    resume delivery bound "$((carry - packed))"
    resume assembly delivery "$((setting - carry))"
    # While the stockhand unloads the cart, the new table changes the
    # walking map. His next trip must still refresh its route on reload.
    resume fitted assembly 6
    expect fitted "^table: house 2 .* $safe"
    resume placed fitted "$((2300 - setting - 6))"
    cmp "$tmp/street.castle" "$tmp/placed.castle"
    echo "Reloads matched at the last joint, on the trestle, in transit, during assembly and after fitting."

    resume pending paid 90 "${close[@]}"
    expect pending '^table stock: house 3 logs 3$'
    resume urgent paid 460 --later "$next" job 2 Cook
    expect urgent '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL '
    # No second timber bill after making the urgent ladle.
    awk '/ HOLLOW_BOWL / {carved=1}
         carved && / MAKE_TABLE staged / {if ($6 != 3) exit 1; resumed=1}
         END {if (!resumed) exit 1}' "$tmp/urgent.log"
    expect urgent "^table: house 2 .* $safe"
    resume closed bound 120 "${close[@]}"
    expect closed "^table: house 2 .* $safe"
    echo "Closing the quarter kept all three logs or the finished load. The indoor ladle left the boards intact."

    switch=(--later "$next" job "$hand" Gatherer --later "$next" job 12 Porter)
    resume changed delivery 270 "${switch[@]}"
    resume dropped delivery 6 "${switch[@]}"
    expect dropped '^furniture: .* PACKED from 0 hand 0 home 2 '
    expect dropped '^recipient: .* house 2 Trestle table awaiting pickup$'
    resume relief dropped 264
    expect relief '^recipient: 0 s house 2 Trestle table awaiting pickup$'
    expect relief '^recipient: .* house 2 Trestle table being collected$'
    expect relief '^furniture: .* COLLECTING from 0 hand 12 home 2 '
    # The hand must walk back to the physical bundle, even though
    # the house sheet knows the eventual destination during pickup.
    awk '
        /^furniture: 0 s PACKED/ {x=$12; y=$13; z=$14}
        /^furniture: .* LIFTING_TABLE/ && $8==12 && $10==2 &&
            ($12-x)^2+($13-y)^2+($14-z)^2 <= 0.09 {found++}
        END {exit !found}
    ' "$tmp/relief.log"
    expect relief '^furniture: .* CARRYING_TABLE from 0 hand 12 home 2 '
    expect relief "^table: house 2 .* $safe"
    test "$(grep -c '^table: ' "$tmp/relief.log")" -eq 1
    cmp "$tmp/changed.castle" "$tmp/relief.castle"
    echo "The successor recovered the same bundle from the street after reload."

    # One more log, then follow a real diner from the square. Derive
    # the split points from the run so a timing change cannot skip them.
    resume supper street 400
    expect supper '^bench: .* MAKE_STOOL staged 1 .* shed COVERED Gilbert FIT_JOINT '
    expect supper '^seating: .* PACKED from 3 hand 0 home 0 '
    expect supper '^seating: .* SETTING_TABLE .* home 2 '
    expect supper '^dining: .* TAKING_STEW_HOME house 2 Cedric STEW WALKING .* claim TRUE$'
    expect supper '^dining: .* AT_TABLE house 2 Cedric STEW EATING_SEATED .* claim TRUE$'
    expect supper '^stool: house 2 turned FALSE diner 0$'
    awk '/^dining: .* AT_TABLE house 2 Cedric / {if (!n++) first=$11; last=$11}
         END {if (last-first < 0.30) exit 1}' "$tmp/supper.log"
    cut=$(awk '/ MAKE_STOOL staged 1 .* FIT_JOINT / {print $2; exit}' "$tmp/supper.log")
    load=$(awk '/^seating: .* CARRYING_TABLE / {print $2+2; exit}' "$tmp/supper.log")
    porter=$(awk '/^seating: .* CARRYING_TABLE / {print $8; exit}' "$tmp/supper.log")
    bowl=$(awk '/^dining: .* TAKING_STEW_HOME / {print $2+2; exit}' "$tmp/supper.log")
    bite=$(awk '/^dining: .* AT_TABLE / {print $2+3; exit}' "$tmp/supper.log")
    resume seatwork street "$cut"
    resume carrying seatwork "$((load - cut))"
    resume walking carrying "$((bowl - load))"
    resume eating walking "$((bite - bowl))"
    expect eating '^stool: house 2 turned FALSE diner 2$'
    resume finished eating "$((400 - bite))"
    cmp "$tmp/supper.castle" "$tmp/finished.castle"
    echo "The stool, bowl, seat claim and food matched after reload. Cedric ate and vacated the seat."

    switch=(--later "$next" job "$porter" Gatherer --later "$next" job 12 Porter)
    resume interrupted carrying 120 "${switch[@]}"
    resume loose carrying 2 "${switch[@]}"
    expect loose '^seating: .* PACKED from 0 hand 0 home 2 '
    expect loose '^recipient: .* house 2 Stool awaiting pickup$'
    resume recovered loose 118
    expect recovered '^seating: .* COLLECTING from 0 hand [1-9][0-9]* home 2 '
    expect recovered '^stool: house 2 turned FALSE diner 0$'
    test "$(grep -c '^stool: ' "$tmp/recovered.log")" -eq 1
    cmp "$tmp/interrupted.castle" "$tmp/recovered.castle"
    echo "Reassigning the porter left a single stool to recover."

    hill_street
    expect ten "^table: house 11 owner 7 turned TRUE .* $safe"
    expect ten "^table: house 10 .* turned TRUE .* $safe"
    test "$(grep -c '^table: ' "$tmp/ten.log")" -eq 10
    test "$(grep -Ec "^table: .* $safe" "$tmp/ten.log")" -eq 10
    test "$(grep -c '^stool: ' "$tmp/ten.log")" -eq 10
    expect ten '^dining: .* AT_TABLE house 11 Joan STEW EATING_SEATED '
    expect ten '^dining: .* AT_TABLE house 10 Roger STEW EATING_SEATED '
    awk '/^dining: / {
             if ($NF != "TRUE" || $8 != "STEW" || seen[$2,$6]++) exit 1
             if ($4 == "AT_TABLE" && $9 == "EATING_SEATED" && !sat[$6]++) homes++
         }
         END {if (homes != 10) exit 1}' "$tmp/ten.log"
    echo "All ten homes served supper, including both turned frontages. Every table, bed and street remained reachable."
    exit 0
fi

resume outside croft 1000 "${orders[@]}"
resume hillside start 12200 --turn-stats --later "$next" housing-pull 1270 1050 1292 1072 2 \
    --later 0.033333333333 craft-quarter 1279 1063

if [[ ${1:-} != --shed-only ]]; then workrooms; fi
if [[ ${1:-} == --room-only ]]; then exit 0; fi

expect croft '^croft: house 3 zone 4 STANDING resident 5 bench TRUE active TRUE '
expect croft '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL '
expect croft '^hands: .* Gilbert CARRY_TOOL .* LADLE$'
expect croft '^exchange: tick [0-9]+ Gilbert RETURN_TOOL LADLE$'
expect croft '^hands: .* (Alan|Odo) GIVE_TOOL .* LADLE$'
expect croft '^hands: .* Walter RECEIVE_TOOL .* LADLE$'
expect croft '^hands: .* Walter STIR_POT .* LADLE$'
expect croft '^workshop: LADLE made 1, short 0$'
# Walter finished a meal on the west seat. The log is one metre long
# and 35 cm wide. Allow 20 cm beyond its edges for each worker's feet.
awk '/^hands: .* ((Alan|Odo) GIVE_TOOL|Walter RECEIVE_TOOL) .* LADLE$/ {
    x = $8 - 1222
    y = $9 - 1050
    if (x < 0) x = -x
    if (y < 0) y = -y
    if (x*x + y*y > 2.6*2.6 || (x > 1.625 && x < 2.375 && y < 0.70) ||
        (y > 1.625 && y < 2.375 && x < 0.70)) {
        print "FAIL, handoff on a seat or outside the hearth floor", $0
        exit 1
    }
}' "$tmp/croft.log"

two=$(awk '/ WORKBENCH staged 2 / {print $2 + 1; exit}' "$tmp/croft.log")
carry=$(awk '/ Gilbert CARRY_TOOL .* LADLE$/ {print $2 + 2; exit}' "$tmp/croft.log")
resume partial start "$two" "${home[@]}" --later "$next" job 1 Cook
resume walking partial "$((carry - two))"
# Nothing should move when the croft becomes a timber workshop. Keep
# the original door, resident and indoor work surface across every save.
expect croft '^bench: .* FRAME_SHED .* shed FRAME_LOG Gilbert SET_POST '
expect croft '^bench: .* FIT_TRESTLE .* shed TRESTLE_LOG Gilbert FIT_JOINT '
expect croft '^bench: .* THATCH_SHED .* shed ROOF_STRAW Gilbert LAY_THATCH '
posts=$(awk '/ shed FRAME_LOG Gilbert SET_POST / {print $2 + 2; exit}' "$tmp/croft.log")
roof=$(awk '/ shed ROOF_STRAW Gilbert LAY_THATCH / {print $2 + 2; exit}' "$tmp/croft.log")
resume posts walking "$((posts - carry))"
resume roof posts "$((roof - posts))"
resume returned roof "$((1000 - roof))"
for name in posts roof returned; do
    expect "$name" '^croft: house 3 zone 4 STANDING resident 5 bench TRUE active TRUE at 1249.88 1045.40 18.00$'
    expect "$name" '^shed: house 3 [A-Z_]+ at 1246.69 1048.22 door 1249.75 1048.50$'
done
expect returned '^shed: house 3 COVERED '
cmp "$tmp/croft.castle" "$tmp/returned.castle"
echo "The shed rose in three paid stages. All four reloads matched the uninterrupted run."

# A replacement uses the delivered frame log. A new cook takes priority
# over the roof without turning the paid sheaf into timber or losing it.
resume relief_posts posts 240 --later "$next" job 5 Gatherer
expect relief_posts '^bench: .* shed FRAME_LOG Isabel SET_POST '
expect relief_posts '^shed: house 3 COVERED '
# The extra ladle can push thatching past bedtime. Follow the next shift.
resume urgent roof 1000 --later "$next" job 2 Cook
expect urgent '^bench: .* CARVE_LADLE staged 2 at 1249.88 1045.40 .* Gilbert HOLLOW_BOWL '
expect urgent '^workshop: LADLE made 2, short 0$'
expect urgent '^shed: house 3 COVERED '
awk '/ HOLLOW_BOWL / {used=1} used && / THATCH_SHED / {
    if ($12 != "ROOF_STRAW") exit 1
    resumed=1
} END {if (!resumed) exit 1}' "$tmp/urgent.log"

expect outside '^bench: .* MAKE_BUCKET staged 2 .* shed COVERED Gilbert SEAT_STAVES '
expect outside '^bench: .* CARVE_ROLL staged 2 .* shed COVERED Gilbert FIT_HANDLE '
expect outside '^workshop: BUILDERS_ROLL made 1, short 0$'
expect outside '^workshop: BUCKET made 1, short 0$'
pail=$(awk '/ shed COVERED Gilbert SEAT_STAVES / {print $2 + 2; exit}' "$tmp/outside.log")
resume pail croft "$pail" "${orders[@]}"
resume clear pail 50 "${close[@]}"
expect clear '^bench: .* NO_PROJECT staged 2 at 1246.69 1048.22 .* shed COVERED '
expect clear '^bench: .* NO_PROJECT staged 1 at 1246.69 1048.22 .* shed COVERED '
expect clear '^shed: house 3 COVERED '
echo "Isabel reused the frame log. The urgent ladle left the roof straw in place. Bulky orders used the trestle."

# At this 45-degree frontage the nominal stance is on a step. Check
# that the carpenter found level footing for all three operations.
expect hillside 'house 11 \(STANDING, .*Joan.*0 not at its pad'
expect hillside '^croft: house 11 zone 3 STANDING resident 7 bench TRUE active TRUE '
expect hillside '^shed: house 11 COVERED '
for stroke in SET_POST FIT_JOINT LAY_THATCH; do
    expect hillside "^bench: .* shed .* Gilbert $stroke .* feet .* 24.25$"
done
# A stockhand leaving the old meeting point cut through the trestle
# while the carpenter was thatching. Read the whole bout, not just the end.
for name in croft outside hillside; do
    if grep '^shed occupied:' "$tmp/$name.log"; then
        echo "FAIL in $name, somebody walked through the work surface"
        exit 1
    fi
done
echo "Joan kept her home and deliveries stayed clear of the trestle on the hillside."

if [[ ${1:-} == --shed-only ]]; then exit 0; fi

resume relief_walk walking 100 --later "$next" job 5 Gatherer
expect relief_walk '^hands: .* Walter RECEIVE_TOOL .* LADLE$'
expect relief_walk '^workshop: LADLE made 1, short 0$'
echo "Gilbert returned the ladle to the rack. The stockhand and Walter met clear of the seat, after a reload."

# Moving the quarter must recover the old logs before fitting the new home.
resume moved partial 600 "${close[@]}" --later "$next" craft-quarter 1240 1055
expect moved '^bench: .* NO_PROJECT staged 2 at 1249.88 1045.40 '
expect moved '^bench: .* NO_PROJECT staged 1 at 1249.88 1045.40 '
expect moved '^bench: .* WORKBENCH staged 0 at 1241.38 1054.26 '
expect moved '^croft: house 1 zone 3 STANDING resident 1 bench TRUE active TRUE '
expect moved '^workshop: LADLE made 1, short 0$'
resume closed croft 10 "${close[@]}"
expect closed '^croft: house 3 zone 4 STANDING resident 5 bench TRUE active FALSE '
resume reopened closed 10 "${home[@]}"
expect reopened '^croft: house 3 zone 4 STANDING resident 5 bench TRUE active TRUE '
expect reopened '^workshop: bench TRUE, staged 0, order MAKE_TABLE$'
expect reopened '^shed: house 3 COVERED '
echo "The new quarter recovered the logs. Reopening a fitted croft kept its resident and paid bench."

resume whole start 800 --later "$next" job 1 Cook
expect whole '^bench: .* WORKBENCH staged 4 .* Gilbert FIT_JOINT '
expect whole '^bench: .* CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL '
expect whole '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
expect whole '^workshop: LADLE made 1, short 0$'
expect whole '^hands: .* GIVE_TOOL .* LADLE$'
expect whole '^hands: .* Walter RECEIVE_TOOL .* LADLE$'
expect whole '^kit: LADLE .* rack, Walter [0-9]+, Juliana '
awk '/^hands: .* STIR_POT / && seen[$2]++ {print "Two cooks stirring at", $2; exit 1}' "$tmp/whole.log"

frame=$(awk '/ WORKBENCH staged 4 .* Gilbert FIT_JOINT / {print $2 + 2; exit}' "$tmp/whole.log")
carve=$(awk '/ CARVE_LADLE staged 2 .* Gilbert HOLLOW_BOWL / {print $2 + 1; exit}' "$tmp/whole.log")
resume frame start "$frame" --later "$next" job 1 Cook
resume carve frame "$((carve - frame))"
# This historical fixture deliberately gives foresters both tools.
resume end carve "$((800 - carve))" --duty-stats
expect end '^duty: 0 s [0-9]+ Gilbert want AXE\+BUILDERS_ROLL holding AXE\+BUILDERS_ROLL '
cmp "$tmp/whole.castle" "$tmp/end.castle"
echo "Four logs built the bench and two paid for Walter's ladle. Both reloads matched through cooking."

# Interrupt the first pot after delivery. A saved cooking task owns the
# stirring position until the cook changes jobs. The ladle stays personal.
# Kitchen events count ticks. Only the hand samples carry elapsed seconds.
stir=$(awk '/^hands: [0-9]+ s Walter RECEIVE_TOOL .* LADLE$/ {ready=1}
            ready && /^hands: [0-9]+ s Juliana STIR_POT .* LADLE$/ {print $2 + 3; exit}' "$tmp/whole.log")
test -n "$stir" || { echo "FAIL, Juliana never started a pot after delivery"; exit 1; }
resume pot carve "$((stir - carve))"
resume relief pot 300 --later "$next" job 13 Gatherer
expect relief '^hands: 0 s Juliana STIR_POT .* LADLE$'
expect relief '^hands: .* Walter STIR_POT .* LADLE$'
expect relief '^kit: LADLE .* rack [0-9]+, Walter [1-9][0-9]*$'
echo "Only one cook stirred. After Juliana changed jobs Walter finished the pot with his own ladle."

resume cancel frame 120 --later "$next" job 1 Gatherer
expect cancel '^bench: .* NO_PROJECT staged 4 '
expect cancel '^bench: .* NO_PROJECT staged 1 '
expect cancel '^workshop: bench FALSE, staged 0, order NO_PROJECT$'
resume surplus carve 120 --later "$next" job 1 Gatherer
expect surplus '^bench: .* NO_PROJECT staged 2 '
expect surplus '^workshop: bench TRUE, staged 0, order NO_PROJECT$'
expect surplus '^kit: LADLE .* rack, Juliana '
resume change frame 300 --later "$next" job 5 Gatherer
expect change '^bench: .* WORKBENCH staged 4 .* Isabel FIT_JOINT '
expect change '^workshop: LADLE made 1, short 0$'
echo "Cancelled jobs recovered the timber. Isabel could take over Gilbert's paid work."

resume many start 600 "${orders[@]}"
expect many '^bench: .* MAKE_BUCKET staged 2 .* SEAT_STAVES '
expect many '^bench: .* CARVE_ROLL staged 2 .* FIT_HANDLE '
expect many '^workshop: BUCKET made 1, short 0$'
expect many '^workshop: BUILDERS_ROLL made 1, short 0$'
expect many '^workshop: AXE made 0, short 3$'
expect many '^workshop: PICKAXE made 0, short 1$'
expect many '^kit: BUCKET .* rack(, [A-Za-z]+ [0-9]+){5}$'
expect many '^kit: BUILDERS_ROLL .* rack(, [A-Za-z]+ [0-9]+){7}$'
echo "Five porters have buckets and seven builders have rolls. Forged tools stayed in short supply."
