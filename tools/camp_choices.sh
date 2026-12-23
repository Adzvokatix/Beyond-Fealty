#!/bin/bash
# Two houses around the same forest yard. Nobody is ordered to build.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Camp choice logs kept in $tmp" >&2' ERR
band=(--seed 1 --day 20 --time 7 --winter-store 10 --reserve meat 60 --band 13
      --gatherers 4 --foresters 3 --porters 2 --hunters 3 --cooks 1)
order_houses() {
    houses=(--square 1222 1050 0 --stockpile-box 1203 1050 2 --lumber-yard 1203 1050
            --later "$1" housing-pull 1196.5 1041 1196.5 1059 2
            --later "$1" housing-pull 1194 1056.5 1212 1056.5 2)
}
run() {
    local name=$1
    shift
    "${BIN:-./bin}/colony_run" "$@" --work-choices --duty-stats --hands-stats --site-map \
        --box-stats --level-stats --log-hours 24 --save "$tmp/$name.castle" > "$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# Mark both houses while there are fresh logs beside the path.
# By the ten-hour rebuild, two workers have shared a site, both
# plots have builders and there are still loose logs to haul.
order_houses 2.25
run full "${band[@]}" "${houses[@]}" --days 6 &
full=$!
run start "${band[@]}" "${houses[@]}" --days 0.416666666667 --builder-stats
run resumed --seed 1 --load "$tmp/start.castle" --days 5.583333333333 &
resumed=$!
wait "$full"
# Change only the demand before a worker compares both trips.
# The same builder faces the same two walks with the same tools.
order_houses 0.1
run usual "${band[@]}" "${houses[@]}" --days 1.1 &
usual=$!
run logs "${band[@]}" "${houses[@]}" --days 1.1 --later 9 wood-reserve 150 &
logs=$!
# The morning salt run now follows a returned bow. Start this pair at
# 16:00 so the next salt trip still interrupts a shovel return. Keep
# the basket trips and felling order identical between the two runs.
shift_rules=(--time 16 --days 1 --no-night-rack --no-timber-clearance --earth-loads)
run old "${band[@]}" "${houses[@]}" "${shift_rules[@]}" --no-camp-choices
wait "$resumed"
wait "$usual"
wait "$logs"

# Another hunter uses the last salt during the walk back with the shovel.
run salt "${band[@]}" "${houses[@]}" "${shift_rules[@]}"
awk '
    # Another kill can use the last salt during a shovel return.
    # Count transfers, not a tool the hunter merely walked towards.
    /^holding:/ {
        name=$4
        if ($5=="RETURNED" && $6=="SHOVEL") salt[name]=1
        else if ($5=="TOOK" && $6=="BOW" && salt[name]==3) salt[name]=4
        else salt[name]=0
    }
    /^duty:/ {
        name=$5
        if (/cart for salt|salt from the lord.s cart|taking [0-9]+ salt to the stockpile/) {
            if ($7!="EMPTY" || $9!="EMPTY" || $11!="EMPTY") bad++
            if (/cart for salt/ && salt[name]==1) salt[name]=2
            if (/taking [0-9]+ salt to the stockpile/ && salt[name]==2) salt[name]=3
        }
        if (salt[name]==4 && $9=="BOW" && /going after deer/) hunted=1
    }
    END {
        if (!hunted) { print "FAIL: expected a shovel return, salt trip and bow pickup for a hunt"; exit 1 }
        if (bad) { print "FAIL: a hunter held or claimed a tool while fetching salt"; exit 1 }
    }
' "$tmp/salt.log"

# Hold the worker, walk, fit, shelter need and habits fixed. A higher
# reserve should turn at least one trip from building to fetching a log.
awk '
    /^choice:/ {
        key=$2 FS $4 FS $8 FS $9 FS $13 FS $15 FS $17 FS $19 FS $24 FS $26 FS $28
        if (NR==FNR && $6=="build") need[key]=$22
        if (NR!=FNR && $6=="haul" && key in need && $22>need[key]) changed=1
    }
    END {
        if (!changed) { print "FAIL: wood demand did not change the choice"; exit 1 }
    }
' "$tmp/usual.log" "$tmp/logs.log"

grep -q '^housing: 0 standing, 2 being built, .*built by .*built by ' "$tmp/start.log"
grep -Eq '^helping: [1-9][0-9]* .*at one house at once 2;' "$tmp/start.log"
grep -Eq '^colony: .*[1-9][0-9]* lying' "$tmp/start.log"
grep -q '^state:' "$tmp/old.log"
# Compare two complete first days with only camp choices changed.
grep -q '^choice: .* build house ' "$tmp/salt.log"
if grep -q '^choice:' "$tmp/old.log" || cmp -s "$tmp/old.castle" "$tmp/salt.castle"; then
    echo "FAIL: disabling camp choices should restore hauling first"
    exit 1
fi

awk '
    /^choice:/ {
        i=$4
        if ($6=="haul" && $20<$9 || $6=="build" && $9<$20) bad++
        if ($8<1 || $19<1 || $13<=0 || $24<=0 || $15<0 || $26<0) bad++
        if ($6=="haul") {
            haul[i]=1
            if ($26>$15 && $24>$13) fit=1
        }
        if ($6=="build" && $15<$26) build[i]=1
        if ($17>0) familiar=1
        if ($28>0) cutting=1
        if (!most || $22>most) most=$22
        if (!least || $22<least) least=$22
        if (!worker[i]++) workers++
    }
    /^duty:/ {
        i=$4
        if (/cart for salt|salt from the lord.s cart|taking [0-9]+ salt to the stockpile/) {
            if ($7!="EMPTY" || $9!="EMPTY" || $11!="EMPTY") bad++
        }
        if (haul[i] && /lifting a log/) lifted[i]=1
        if (build[i] && $12=="PICKING" && /hovel/) site[i]=1
        if (lifted[i] && $12~/^EATING/) ate[i]=1
        if (ate[i] && /hovel/ && $12=="PICKING") back=1
        if (worker[i] && $12=="CHOPPING" && $9!="AXE") bad++
        if (worker[i] && $12=="PICKING" && /levelling the ground for a hovel/ && $9=="SHOVEL") dug[i]=1
    }
    /^site use:/ && $6=="STANDING" {
        if ($8!=17 || $10+$12+$16!=96*$8 || $18!=31 || $20+$22+$26!=64*$18 || $14 || $24) bad++
        if (!finished[$5]++) homes++
    }
    END {
        for (i in worker) if (lifted[i] && site[i] && dug[i]) switched=1
        if (bad || workers<2 || !switched || !back || !fit || !familiar || !cutting || most<=least || homes!=2) {
            print "FAIL: work choice", workers+0, "workers,", homes+0, "homes,", bad+0, "invalid decisions or charges"
            exit 1
        }
        print workers, "foresters weighed the two trips, ate and returned to work. Both houses stand."
    }
' "$tmp/full.log"
grep -q '^choice:' "$tmp/resumed.log"
diff -u <(awk '/^choice:/ && $2>600 {$2-=600; print}' "$tmp/full.log") <(grep '^choice:' "$tmp/resumed.log")
test "$(grep -Ec '^lumber camp hovel at the end: STANDING, residents [1-9][0-9]* [1-9][0-9]*, beds 1 1$' "$tmp/full.log")" = 2
# The original survey and earthwork cost are not saved. Keep the floor,
# door and all the laid path rows, including the comparison at the door.
report() {
    grep -E '^(state:|lumber camp hovel at the end:|camp bay at the end:|  level: hovel |site use: .* STANDING )' "$1" |
        sed -E '/^  level:/ {s/(floor [0-9]+).*; as laid /\1; as laid /; s/; as made:.*; ([0-9]+ stones in its ground)$/; \1/;}'
}
test "$(grep -Ec '^  level: hovel .*floor [0-9]+ .*level with its path at its door' "$tmp/resumed.log")" = 2
diff -u <(report "$tmp/full.log") <(report "$tmp/resumed.log")
cmp "$tmp/full.castle" "$tmp/resumed.castle"
echo "The choices, materials, door approaches, four residents and full save match after reload."
rm -rf "$tmp"
