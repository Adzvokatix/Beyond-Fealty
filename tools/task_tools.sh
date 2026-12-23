#!/bin/bash
# Seed 1, standard orders. Find a real change of duty without scripting
# a change of job. Replay the orders still to come after each save.
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'if [ "$?" = 0 ]; then rm -rf "$tmp"; else echo "Tool logs kept in $tmp" >&2; fi' EXIT

run() {
    local name=$1
    shift
    "$@" --hands-stats --duty-stats --tool-stats --save "$tmp/$name.castle" \
        >"$tmp/$name.log" 2>&1 || { tail -12 "$tmp/$name.log"; exit 1; }
}

# In this opening a reach takes 20 ticks. A second reach for the
# same hook on the very next tick leaves no time to do the work.
# Watch ownership, since an interrupted reach can leave a tool in place.
check_exchanges() {
    awk '
        /^holding:/ {
            if (last[$4] == $6 && how[$4] != $5 && $3 - when[$4] <= 21) {
                print "FAIL: immediate reversal", prev[$4], $0
                exit 1
            }
            last[$4] = $6
            how[$4] = $5
            when[$4] = $3
            prev[$4] = $0
            count++
        }
        END {if (!count) exit 1}
    ' "$1"
}

days() { awk -v s="$1" 'BEGIN {printf "%.12f", s / 1440}'; }
# The save contains the orders already given. Schedule only those
# that fall in the resumed interval of the standard playthrough.
resume() {
    local name=$1 source=$2 start=$3 stop=$4 workers=$5
    shift 5
    local -a pending=()
    order() {
        local second=$((60 * $1))
        shift
        if ((start < second && second <= stop)); then
            pending+=(--later "$(awk -v s="$((second - start))" 'BEGIN {printf "%.12f", s / 60}')" "$@")
        fi
    }
    order 24 stable-box 1206.5 1050 2
    order 54 road 1212 1041 1130 1041
    order 55 stockpile-box 1140 1035.5 4
    order 56 lumber-yard 1140 1035.5
    run "$name" "${BIN:-./bin}/colony_run" --seed 1 --load "$tmp/$source.castle" \
        "${pending[@]}" --days "$(days "$((stop - start))")" --workers "$workers" "$@"
}

# The saved builder may finish the stroke or be sent to a new job.
# Capture the first climb in the normal run so no day has to be replayed.
check_ladder() {
    local second id who site log=$1
    read -r second id who site < <(awk '/^climb:/ {print $2, $4, $5, $7; exit}' "$log") || {
        echo "FAIL: no builder climbed to the first roof"; return 1;
    }
    # The first roof ready can be any of the three. Rungs are
    # reported for all ladders, strokes only for the selected site.
    resume top up "$second" "$((second+2))" 2 --wright-site "$site"
    grep -q "^duty: 0 s $id $who .*climbing to the eave$" "$tmp/top.log" || {
        echo "FAIL: saved $who on the wrong leg of the climb at site $site"; return 1;
    }
    grep -q "^rungs: 0 s $who site $site " "$tmp/top.log" || {
        echo "FAIL: $who did not reload on the ladder at site $site"; return 1;
    }
    grep -q "^wright: 2 s $who LAY_THATCH .* aloft$" "$tmp/top.log" || {
        echo "FAIL: no thatching stroke by $who at site $site two seconds after the climb save"; return 1;
    }
    local expected
    expected=$(sed -n 's/^after climb: //p' "$log")
    if [[ -z $expected || $(sed -n 's/^state: //p' "$tmp/top.log") != "$expected" ]]; then
        echo "FAIL: $who did not resume at the same point on the roof"; return 1
    fi
    resume down up "$second" "$((second+1))" 2 --later 0.01666666667 job "$id" Gatherer --wright-site "$site"
    resume back down "$((second+1))" "$((second+41))" 2 --wright-site "$site"
    awk -v who="$who" '
        /^rungs: / && $4 == who { if ($2 == 1) down=$8; else if (down && $2 == 0) loaded=$8 }
        /^duty:/ && $5 == who && /coming down the ladder/ && $9 == "BUILDERS_ROLL" {descended++}
        /^duty:/ && $5 == who && /returning builder/ && descended {at_rack++}
        /^holding:/ && $4 == who && $5 == "RETURNED" && $6 == "BUILDERS_ROLL" && at_rack {returned++}
        /^wright:/ && $4 == who {bad++}
        END {
            if (!down || !loaded || down >= 0.65 || loaded >= 0.65 || returned != 1 || bad) {
                print "FAIL: descent, reload, returns, strokes", down, loaded, returned, bad
                exit 1
            }
        }
    ' "$tmp/down.log" "$tmp/back.log"
    echo "$who climbed to the first roof. A new job brought the builder down and the roll back to the rack."
}

if [[ ${1:-} == --storehouse ]]; then
    # Water becomes useful once the carpenter fits the storehouse barrels.
    run store tools/today_run.sh 41 --workers 2 --save-climb "$tmp/up.castle"
    check_ladder "$tmp/store.log"
    check_exchanges "$tmp/store.log"
    awk '
        /^duty:/ && /waiting for food on its way to the pot/ {
            if ($7 != "LADLE" || $9 != "LADLE") bad++
            ready[$5] = 1
        }
        /^exchange:/ && $6 == "LADLE" {delete ready[$4]}
        /^duty:/ && ready[$5] && $12 == "STIRRING" {stirred++; delete ready[$5]}
        /^duty:/ && /drawing water/ {
            water++
            if ($7 != "BUCKET" || $9 != "BUCKET") bad++
        }
        /^hands:/ && $5 == "DIP_BUCKET" {
            if ($15 != "BUCKET" || $6 < 0 || $6 > 1) bad++
            if ($16 == 0) empty[$4] = 1
            if ($16 == 1 && empty[$4]) filled++
        }
        /^storehouse: .*water barrels .* [1-9][0-9]* water[;,]/ {stored++}
        END { if (!water || bad || !stored || !filled || !stirred) {
            print "FAIL: water trips, wrong tools, full barrels, dips, ladle kept", water, bad, stored, filled, stirred
            exit 1
        }}' "$tmp/store.log"
    echo "Porters drew water with buckets alone and stocked the storehouse barrels."
    echo "The cook kept the ladle from a promised delivery through stirring."
    exit 0
fi

# A single forester can run out of building timber before the roof.
# Her next log has to survive a change from axe to mallet, including a
# save at the hook. The five starting logs exercise the firewood reserve.
check_ladder_log() {
    local cli=${BIN:-./bin}/colony_run second id who cell
    # With one forester, carrying the scaffold and finishing the gables
    # takes two shifts. The log exchange and first setup follow on day three.
    local span=$((3 * 1440))
    local land=(--seed 1 --stake 1178 1078 --path 1176 1076 1194 1076 --path 1176 1076 1140 1076
                --stockpile 1180 1070 1190 1075 --camp 1172 1082 --camp-built --paths-built
                --housing 1141 1077 1167 1077 --band 6 --gatherers 2 --foresters 1 --porters 1 --hunters 1 --cooks 1
                --supply wood 5 --supply straw 150 --supply stone 60 --supply berries 3000 --supply meat 100
                --day 20 --time 5.5 --workers 2 --wright-stats)
    run scarce "$cli" "${land[@]}" --days "$(days "$span")"
    read -r second id who cell < <(awk '
        /^ladder log:/ && /returning axe/ {t=$3; id=$5; who=$6; c=$8}
        /^holding:/ && $4 == who && $5 == "RETURNED" && $6 == "AXE" {print t,id,who,c; exit}
    ' "$tmp/scarce.log") || { echo "FAIL: no ladder log held during an axe return"; return 1; }
    run hook "$cli" "${land[@]}" --days "$(days "$second")"
    run collect "$cli" --seed 1 --load "$tmp/hook.castle" --days "$(days "$((span-second))")" --workers 2 --wright-stats
    cmp "$tmp/scarce.castle" "$tmp/collect.castle"
    awk -v id="$id" -v who="$who" -v cell="$cell" '
        /^ladder log:/ && $6 == who {
            if ($8 != cell || !$10) bad++
            if ($3 == 0 && $5 == id) saved++
        }
        /^holding:/ && $4 == who && /RETURNED AXE/ {back++}
        /^holding:/ && $4 == who && /TOOK BUILDERS_ROLL/ && back {roll++}
        /^duty:/ && $5 == who && /fetching a log to make a ladder/ && roll {fetch++}
        /^duty:/ && $5 == who && /making a ladder|carrying the ladder to a hovel|setting the ladder/ {
            if (!fetch || $9 != "BUILDERS_ROLL") bad++
        }
        /^assembly:/ && $5 == who && $11 == 1 && !$13 {
            if ($NF != "FALSE" || (worked && mark != $17 " " $18)) bad++
            mark=$17 " " $18
            worked++
        }
        /^ladders:/ && /1 made, 1 standing .*0 stored, 0 carried, 0 lost/ {complete++}
        END {if (!saved || back != 1 || !worked || !complete || bad) {
            print "FAIL: saved log, axe returns, work, ladder, wrong tools or obstructed rails",saved,back,worked,complete,bad
            exit 1
        }}
    ' "$tmp/collect.log"
    run interrupt "$cli" --seed 1 --load "$tmp/hook.castle" --days "$(days 6)" --workers 2 \
        --later 0.01666666667 job "$id" Gatherer --wright-stats
    grep -q "^later, .*$who is now gatherer" "$tmp/interrupt.log"
    awk -v who="$who" '
        /^ladder log:/ && $6 == who && $3 > 0 {bad++}
        /^assembly:/ || /^holding: .* TOOK BUILDERS_ROLL/ {bad++}
        END {if (bad) {print "FAIL: log kept after reassignment"; exit 1}}
    ' "$tmp/interrupt.log"
    echo "$who put the axe away, collected the roll and reclaimed the log from stack $cell."
}
check_ladder_log
if [ "${1:-}" = --ladder-log ]; then exit 0; fi

# The first ladder can be saved on the rests. Continue through setup
# on one branch. On the other, return both the log and the tool.
check_assembly() {
    local raised=$1 second id who stock expected actual lifting
    read -r second id who < <(awk '
        /^assembly:/ && $7 == 4 && $11 == 1 && $13 == 0 {print $2,$4,$5; exit}
    ' "$tmp/roof.log") || { echo "FAIL: no first ladder with four rungs"; return 1; }
    run making tools/today_run.sh "$(days "$second")" --workers 2 --wright-stats
    lifting=$(awk -v id="$id" '
        /^assembly:/ && $4 == id && $7 == 10 && $9 >= 0.55 {print $2; exit}
    ' "$tmp/roof.log")
    [[ -n "$lifting" ]] || { echo "FAIL: no ladder lifting off the rests"; return 1; }
    resume balanced making "$second" "$lifting" 2 --wright-stats
    resume stand balanced "$lifting" "$raised" 2 --wright-stats
    expected=$(sed -n "s/^assembly: $second s $id //p" "$tmp/roof.log")
    actual=$(sed -n "s/^assembly: 0 s $id //p" "$tmp/balanced.log")
    [[ -n "$expected" && "$expected" = "$actual" ]] || { echo "FAIL: the rung or log changed on load"; return 1; }
    expected=$(sed -n "s/^assembly: $lifting s $id //p" "$tmp/roof.log")
    actual=$(sed -n "s/^assembly: 0 s $id //p" "$tmp/stand.log")
    [[ -n "$expected" && "$expected" = "$actual" ]] || { echo "FAIL: the shoulder lift changed on load"; return 1; }
    awk -v who="$who" '
        /^assembly:/ && $5 == who {
            if (($7 != last && $7 != last + 1 && count) || $11 != 1 || $13) bad++
            last=$7
            count++
        }
        /^assembly:/ && $5 == who && $7 == 10 {lifting++}
        /^duty:/ && $5 == who && /carrying the ladder/ && last == 10 && lifting {carried++}
        END {if (bad || !carried) {print "FAIL: ladder assembly before pickup"; exit 1}}
    ' "$tmp/balanced.log" "$tmp/stand.log"

    resume stop_making making "$second" "$((second+2))" 2 --later 0.01666666667 job "$id" Gatherer --wright-stats
    # Another forester can stack a log during these two seconds.
    # Compare at the same instant on the uninterrupted branch.
    stock=$(awk -v id="$id" '/^assembly:/ && $2==2 && $4==id && $11==1 {print $15; exit}' "$tmp/balanced.log")
    [[ -n $stock ]] || { echo "FAIL: no comparison stock during assembly"; return 1; }
    grep '^colony:' "$tmp/stop_making.log" | tail -1 | grep -q " $((stock+1)) logs stored," || {
        echo "FAIL: the unused log did not go back to storage"; return 1;
    }
    # A late shift can end before another builder takes over.
    resume resume_roof stop_making "$((second+2))" "$((second+602))" 2 --wright-stats
    # Foresters can stack more logs while the job changes hands.
    # Sample the stock at the end of the replacement's approach.
    # A transfer can finish a tick before the first assembly stroke.
    local taking before
    taking=$(awk -v who="$who" '
        /^duty:/ && /fetching a log to make a ladder/ {fetch[$5]=1; next}
        /^duty:/ && fetch[$5] {at[$5]=$2; delete fetch[$5]}
        /^assembly:/ && $5 != who && !$7 {print at[$5]; exit}
    ' "$tmp/resume_roof.log")
    [[ -n $taking && $taking -gt 1 ]] || { echo "FAIL: no replacement began the ladder"; return 1; }
    resume before_take stop_making "$((second+2))" "$((second+1+taking))" 2
    before=$(sed -nE 's/^colony: .* ([0-9]+) logs stored,.*/\1/p' "$tmp/before_take.log" | tail -1)
    [[ -n $before && $before -gt 0 ]] || { echo "FAIL: missing replacement timber"; return 1; }
    awk -v who="$who" -v stock="$((before-1))" '
        /^assembly:/ && $5 == who && $2 > 0 {bad++}
        /^duty:/ && $5 == who && /carrying the ladder/ {bad++}
        /^holding:/ && $4 == who && $5 == "RETURNED" && $6 == "BUILDERS_ROLL" {returned++}
        /^assembly:/ && $5 != who && !$7 && $11 == 1 && !$13 && $15 == stock {other=$5}
        /^duty:/ && $5 == other && /carrying the ladder/ {carried++}
        /^rails:/ && $5 == other && /setting the ladder/ {setting++}
        /^lift:/ && $4 == other && /setting the ladder/ && $6>=0.95 && setting {raised++}
        # Another ladder may be in transit. Account for it separately.
        /^ladders:/ && $4>=1 && $2==$4+$9+$11 && $13==0 && raised {complete++}
        END {
            if (returned != 1 || !carried || !complete || bad) {
                print "FAIL: roll returns, replacement, standing, errors",returned,other,complete,bad
                exit 1
            }
            print who " returned the log and tool roll. " other " made the first ladder."
        }
    ' "$tmp/stop_making.log" "$tmp/resume_roof.log"
}

free_return() {
    # A spare can come down between stone deliveries, after bedding
    # or before another site opens. Follow the same pair of empty hands
    # from the approach, through the lift, to an increase in storage.
    awk -v site="${2:-0}" '
        /^holding:/ {delete free[$4]}
        /^duty:/ {
            who=$5
            if ($7 != "EMPTY" || $9 != "EMPTY" || $11 != "EMPTY") delete free[who]
            else if (/going for the ladder/) free[who]=1
        }
        /^rails:/ && /taking down the ladder/ && (!site || site==$7) && free[$5]==1 {free[$5]=2}
        /^ladder load:/ {
            who=$5
            if ($7=="TRUE" && free[who]==2) {
                free[who]=3
                stored[who]=$9
            } else {
                if ($7=="FALSE" && free[who]==3 && $9==stored[who]+1) returned=who
                delete free[who]
            }
        }
        END {
            if (!returned) exit 1
            print returned " put a spare ladder away without borrowing a roll."
        }
    ' "$1"
}

check_spare() {
    local log=$1 second start site at
    awk '/^ladders:/ {ok=($2>0 && $2==$4+$9+$11 && $13==0)}
         END {if (!ok) {print "FAIL: unaccounted ladder at the end of the roof run"; exit 1}}' "$log"
    if free_return "$log"; then return; fi

    # If every spare went back with a roofer, repeat the first
    # such pickup with a fresh forester. The whole roof crew may
    # still be wearing rolls when the last roofer steps off.
    read -r second site < <(awk '
        /^rails:/ && /taking down the ladder/ && $9>0.2 && !step[$5] {step[$5]=$2-1 " " $7}
        /^duty:/ && /carrying the ladder to the stockpile/ && step[$5] {print step[$5]; exit}
        /^ladder load:/ && $7=="FALSE" {delete step[$5]}
    ' "$log") || { echo "FAIL: no spare ladder trip to hand over"; return 1; }
    # Hand the work to a gatherer one second before the lift. The
    # new forester may have just gone to bed. Keep all pending orders.
    start=$end
    if ((second <= start)); then
        start=$((second-1))
        run ready tools/today_run.sh "$(days "$start")" --workers 2
    fi
    at=$(awk -v s="$((second-start))" 'BEGIN {printf "%.12f",s/60}')
    local source=day
    if ((start != end)); then source=ready; fi
    resume spare "$source" "$start" "$((second+720))" 2 \
        --later "$at" job 5 Gatherer --later "$at" job 6 Gatherer --later "$at" job 7 Gatherer \
        --later "$at" job 1 Forester --wright-stats
    free_return "$tmp/spare.log" "$site" || {
        echo "FAIL: no empty-handed pickup and return at house $site after the crew change"; return 1;
    }
}

# The first ladder can rise before the west road order. Follow assembly
# from the founding and retain every pending order across each reload.
check_lifts() {
    # The first house ready for thatch can be any of the three.
    # The same ladder can move to the second slope after a night's sleep.
    local start pickup id who site span=$((end+3240))
    run roof tools/today_run.sh "$(days "$span")" --workers 2 \
        --wright-stats --save-climb "$tmp/up.castle"
    check_ladder "$tmp/roof.log"
    check_spare "$tmp/roof.log"
    read -r start pickup id who site < <(awk '
        /^rails:/ && $9 > 0.05 && $9 < 0.95 {
            if (!start && /setting the ladder/) {start=$2; id=$4; site=$7}
            if (id == $4 && site == $7 && /taking down the ladder/) {print start,$2,id,$5,site; exit}
        }
    ' "$tmp/roof.log") || { echo "FAIL: missing ladder setup or pickup"; return 1; }
    check_assembly "$start"
    resume lower stand "$start" "$pickup" 2 --wright-stats
    # Another roofer can borrow the ladder before the run ends. Save
    # at the first actual return after the move across the first roof.
    local stored
    stored=$(awk -v pickup="$pickup" '
        /^ladder load:/ && $3 > pickup {
            if ($7 == "TRUE") stock[$5]=$9
            else {
                if (($5 in stock) && $9 == stock[$5]+1) {print $3; exit}
                delete stock[$5]
            }
        }
    ' "$tmp/roof.log")
    [[ -n $stored ]] || { echo "FAIL: no ladder returned after pickup"; return 1; }
    resume other lower "$pickup" "$stored" 2 --wright-stats
    grep -q "^rails: 0 s $id $who site $site .* setting the ladder" "$tmp/lower.log"
    grep -q "^rails: 0 s $id $who site $site .* taking down the ladder" "$tmp/other.log"
    grep -q "^rails: .* $id $who site $site .* setting the ladder" "$tmp/other.log"
    awk '/^ladders:/ {ok=($2>0 && $2==$9 && $4==0 && $11==0 && $13==0)}
         END {if (!ok) {print "FAIL: ladder missing at the stockpile handoff"; exit 1}}' "$tmp/other.log"
    resume finish other "$stored" "$span" 2 --wright-stats
    cmp "$tmp/roof.castle" "$tmp/finish.castle"

    # Interrupt that pickup on the first step. The ladder stays at
    # the eave and the worker puts the roll back at the rack. The
    # west road can put that pickup at bedtime. Allow the next shift
    # to wake and move the same ladder after the interrupted lift.
    resume leave lower "$pickup" "$((pickup+600))" 2 --later 0.01666666667 job "$id" Gatherer --wright-stats
    awk -v who="$who" -v site="$site" -v reset_at="$tmp/reset_at" '
        /^rails:/ && $5 == who && $7 == site && /taking down the ladder/ {initial=$9; placed=$11}
        /^lift:/ && $4 == who && /setting the ladder/ {
            if ($6 < last || $6 < initial - 0.04) bad++
            last=$6
            if ($6 > initial) reversed++
        }
        /^rails:/ && $5 != who && $7 == site && /taking down the ladder/ && $11 == placed {replacement=$5}
        /^ladder load:/ && $5 == replacement && $7=="TRUE" {taken++}
        /^rails:/ && $5 == replacement && $7 == site && /setting the ladder/ && $11 == placed && taken {
            if (!moved) print $2+2 >reset_at
            moved++
        }
        /^lift:/ && $4 == replacement && /setting the ladder/ && $6>=0.95 && moved {reset++}
        /^holding:/ && $4 == who && $5 == "RETURNED" && $6 == "BUILDERS_ROLL" {returned++}
        /^duty:/ && $5 == who && /carrying the ladder/ {bad++}
        /^ladders:/ && reset && $2>0 && $2==$4+$9+$11 && $13==0 {balanced++}
        END {if (!initial || !reversed || last < 0.95 || !balanced || !reset || returned != 1 || bad) {
            print "FAIL: pickup, reversal, balance, replacement, returns, errors",initial,reversed,balanced,replacement,returned,bad
            exit 1
        }}
    ' "$tmp/leave.log"
    # The new roofer may finish and return the ladder within the
    # observed shift. Check the standing ladder just after setup.
    local reset_at
    read -r reset_at <"$tmp/reset_at"
    resume stood lower "$pickup" "$((pickup+reset_at))" 2 --later 0.01666666667 job "$id" Gatherer
    awk '/^ladders:/ {ok=($4>=1 && $2==$4+$9+$11 && $13==0)}
         END {if (!ok) {print "FAIL: the replacement left no ladder standing"; exit 1}}' "$tmp/stood.log"
    echo "$who moved the same ladder after both reloads. An interrupted pickup left it against the eave."
}

# A worker can spend the first two mornings on pads and frames.
end=4320
run day tools/today_run.sh "$(days "$end")" --workers 2
check_exchanges "$tmp/day.log"
# Between full trays the porter keeps the pick. With the stock target
# met and no other destination, even a porter must leave it at the rack.
awk '
    /^holding:/ && $6 == "PICKAXE" {
        if ($5 == "TOOK") loads[$4] = 0
        if ($5 == "RETURNED" && loads[$4] >= 2) returned[$4] = 1
    }
    /^duty:/ && $9 == "PICKAXE" && /putting down stone/ {loads[$5]++}
    /^duty:/ && /the stocks are full/ {
        if ($9 ~ /^(PICKAXE|BUCKET|SICKLE)$/) bad++
        if (returned[$5] && $7 == "EMPTY" && $9 == "EMPTY") rested++
    }
    END {
        if (!rested || bad) {
            print "FAIL: no porter rested after returning a shared pick, or tools kept with full stores",rested,bad
            exit 1
        }
    }
' "$tmp/day.log"
check_lifts

# The runner checks the hands doing the work. Here follow one individual
# from felling through two separate, completed reaches at the rack.
awk '
    /^duty:/ {
        if ($2 == 0 && $4 >= 5 && $4 <= 7 && $9 == "AXE") cutters++
        if ($2 == 0 && ($4 == 8 || $4 == 9) && $9 == "EMPTY") porters++
        if ($12 == "CHOPPING" && $9 == "AXE") cut[$5] = 1
        if ($12 == "PICKING" && /levelling the ground/ && $9 == "SHOVEL") level++
        if (/gathering stone/ && $9 != "PICKAXE") bad++
        if ($12 == "STIRRING" && $9 == "LADLE") pot++
        if ($12 == "AIMING" && $9 == "BOW") hunt++
        if (stowed[$5] && $7 == "SHOVEL" && $9 == "EMPTY" && $11 == "SHOVEL") free_hands[$5] = 1
        if ($2 > 1440 && /going for a horse|leading a horse|backing a horse/) {
            if ($7 != "EMPTY" || $9 != "EMPTY") bad++
            reins++
        }
        if ($9 == "PICKAXE" && /gathering stone/) rock++
        if (stopping[$5] && took[$5] && $9 == "BUILDERS_ROLL" && $12 == "PICKING" && /hovel/ && !/levelling/) built[$5] = 1
        if ($2 > 1440 && built[$5] && $7 == "AXE" && $9 == "BUILDERS_ROLL" && $12 == "PUTTING_DOWN") swap[$5] = $2
        if (!chosen && swap[$5] && $12 == "CHOPPING" && $9 == "AXE") {
            print $5, stopping[$5], swap[$5]
            chosen = 1
        }
    }
    # A reach can end with the worker keeping a tool for another patch.
    # Follow the change in ownership, including between whole seconds.
    /^holding:/ && $6 == "BOW" {
        if ($5 == "RETURNED") stowed[$4] = 1
        else delete stowed[$4]
        delete free_hands[$4]
    }
    /^holding:/ && $6 == "SHOVEL" {
        if ($5 == "TOOK") {
            if (stowed[$4] && free_hands[$4] && !changed[$4]++) hunters++
            if (loan[$4]) bad++
            loan[$4] = 1
        } else {
            if (!loan[$4]) bad++
            if (digging[$4]) returned++
            delete loan[$4]
            delete digging[$4]
        }
    }
    /^hands:/ && $5 == "DIG" {
        if (!loan[$4]) bad++
        digging[$4] = 1
        digs++
        if ($15 != "SHOVEL" || $6 < 0 || $6 > 1) bad++
    }
    /^hands:/ && $5 == "STRIKE_STONE" {
        if ($15 != "PICKAXE" || $6 < 0 || $6 > 1) bad++
        if ($6 >= 0.88) contact++
        if ($16 > 0) next_block++
    }
    /^hands:/ && ($5 == "TAKE_TOOL" || $5 == "RETURN_TOOL") {
        # In this square the rack faces south. Check the actual palm
        # target against the feet, including when two hooks are in use.
        across = $8 - $12
        reach = $13 - $9
        if (reach < 0.30 || reach > 0.80 || across * across > 0.09) {
            print "FAIL: standing outside the work position", $0 > "/dev/stderr"
            exit 1
        }
        if ($2 < 1440 && $5 == "RETURN_TOOL" && $NF == "AXE" && cut[$4] && !stopping[$4]) stopping[$4] = $2
        reaches++
    }
    /^exchange:/ && $5 == "RETURN_TOOL" && $6 == "AXE" && cut[$4] {back[$4] = 1}
    /^exchange:/ && $5 == "TAKE_TOOL" && $6 == "BUILDERS_ROLL" && back[$4] {took[$4] = 1}
    END {
        if (hunters < 2) {
            print "FAIL: hunters returning bow and quiver before collecting a shovel", hunters+0 > "/dev/stderr"
            exit 1
        }
        if (cutters != 3 || porters != 2 || !chosen || !pot || !hunt || !rock || !level || !digs || !returned || !reins || !reaches || bad || !contact || !next_block) {
            print "FAIL: opening axes, porters, builder, cook, hunt, stone, earth, digs, returns, reins, wrong tools, hits, follow-up", cutters, porters, chosen, pot, hunt, rock, level, digs, returned, reins, bad, contact, next_block > "/dev/stderr"
            exit 1
        }
    }
' "$tmp/day.log" >"$tmp/which"
# Follow actual loans through cutting and delivery. A second patch
# beyond the reach of the blade needs another step.
awk '
    /^holding:/ && $6 == "SICKLE" {
        if ($5 == "TOOK") {
            if (held[$4]) bad++
            held[$4] = 1
        } else {
            if (!held[$4]) bad++
            if (cut[$4]) back++
            delete held[$4]
            delete cut[$4]
        }
    }
    /^duty:/ && /cutting straw/ && ($7 != "SICKLE" || $9 != "SICKLE") {bad++}
    /^hands:/ && $5 == "REAP_STRAW" {
        if (!held[$4] || $15 != "SICKLE" || $6 < 0 || $6 > 1 || $16 < 0 || $16 > 5) bad++
        # Positions are printed to the nearest centimetre.
        if (($8 - $12)^2 + ($9 - $13)^2 > 0.915^2 || $14 < $10 - 0.14) bad++
        cut[$4] = 1
        if ($16 == 0) first++
        if ($16 > 0 && $6 >= 0.80) drawn++
    }
    END {
        if (!first || !drawn || !back || bad) {
            print "FAIL: fresh cuts, follow-ups, sickles returned, errors", first, drawn, back, bad
            exit 1
        }
    }
' "$tmp/day.log"
echo "Reapers borrowed sickles, cut within reach and put the hooks back."
# Follow full loads by worker. A reservation still belongs to storage.
# A tray can go from stores to a footing or from the quarry straight
# to a wall. Count each change in the tray once across the samples.
awk '
    /^hands:/ && $5 == "STRIKE_STONE" {
        quarry[$4] = 1
        hauling[$4] = claimed[$4] = remaining[$4] = 0
    }
    /^hands:/ && $5 ~ /^(LIFT_STONES|CARRY_STONES|SET_STONES|LAY_STONE)$/ {
        who = $4
        if ($15 != "STONE" || $16 < 0 || $16 > 4 || ($16 == 0 && $5 != "LIFT_STONES")) bad++
        if ($5 == "LIFT_STONES" && $16 == 0) {
            quarry[who] = hauling[who] = remaining[who] = 0
            claimed[who] = 1
        }
        if ($5 == "CARRY_STONES" && $16 == 4) {
            if (quarry[who]) hauling[who] = 1
            if (claimed[who]) collected++
            if (claimed[who] || quarry[who]) remaining[who] = 4
        }
        if ($5 == "SET_STONES") {
            if ($16 == 4 && hauling[who]) delivered++
            quarry[who] = hauling[who] = claimed[who] = remaining[who] = 0
        }
        if ($5 == "LAY_STONE" && remaining[who] && $16 == remaining[who]) {
            if (--remaining[who] == 0) wall++
        }
    }
    END {
        if (!delivered || !collected || !wall || bad) {
            print "FAIL: delivered, collected, four laid, wrong payload", delivered, collected, wall, bad
            exit 1
        }
    }
' "$tmp/day.log"
echo "Workers delivered and collected full trays. Four stones went into the wall one at a time."
read -r worker at swap <"$tmp/which"
run part tools/today_run.sh "$(days "$at")" --workers 2
resume change part "$at" "$swap" 4
grep -Eq "^duty: 0 s [0-9]+ $worker want .* holding AXE .*PUTTING_DOWN .*returning axe" "$tmp/change.log"
# The rack save may also catch other workers midway through a shovel
# stroke. Compare their phase, feet and target on the first paused frame.
awk -v at="$at" '/^hands:/ && $2 == at && $5 == "DIG" {$2=0; print}' "$tmp/day.log" >"$tmp/digging"
awk '/^hands:/ && $2 == 0 && $5 == "DIG" {print}' "$tmp/change.log" >"$tmp/resumed"
cmp "$tmp/digging" "$tmp/resumed"
resume rest change "$swap" "$end" 3
grep -Eq "^duty: 0 s [0-9]+ $worker want AXE holding BUILDERS_ROLL .*PUTTING_DOWN" "$tmp/rest.log"
grep -Eq "^exchange: tick [0-9]+ $worker TAKE_TOOL AXE$" "$tmp/rest.log"
grep -Eq "^duty: .* $worker want AXE holding AXE claim EMPTY CHOPPING" "$tmp/rest.log"
cmp "$tmp/day.castle" "$tmp/rest.castle"
echo "$worker changed from axe to roll and back. Saves at $at and $swap s matched day three."
echo "Hunters took bows, the cook took a ladle and workers returned the shovels after digging."
