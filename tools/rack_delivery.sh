#!/bin/bash
# The working storehouse gets the original frame, spares and loans.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Rack delivery logs kept in $tmp" >&2' ERR
run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers "${CASTLE_RUN_WORKERS:-2}" \
        --days "$(awk -v s="$seconds" 'BEGIN {printf "%.15f", s/1440}')" \
        "$@" --log-hours 12 --caravan-stats --tool-stats \
        --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}
start=(--households --square 1222 1050 0 --stockyard-box 1222 1030.5 4)
end=16000
run through "$end" "${start[@]}"
read -r fold carry < <(awk '
    /^rack:/ && $4=="INSTALLED" {
        if ($14!="TRUE" || $12!="FALSE" || $10!=0) bad++
        if (++installed==1) y=$21
        else if (!raised || $21>y-15 || last=="") bad++
    }
    /^rack:/ && $4=="FOLDING" && $6=="ASSEMBLING" {
        if (installed!=1 || $14!="FALSE" || $10!=0 || $25!=y) bad++
        fold=int($3/20)+1
    }
    /^rack:/ && $4=="MOVING" {
        if (!fold || $12!="FALSE" || $10!=0 || ($14=="TRUE" && !raised)) bad++
        if ($6=="BEARING") {
            if (seen[$5]++ || last!=put) bad++
            last=$5
            if ($5=="OUTER_POSTS") carry=int($3/20)+1
        }
        if ($6=="LOWERING") {
            if (last!=$5 || ($21-$25)^2>1) bad++
            put=$5
            if ($5=="OUTER_POSTS" || $5=="INNER_POSTS" || $5=="SHELF_KIT" ||
                $5=="UPPER_SILL" || $5=="LOWER_SILL") timber++
        }
        if ($6=="ASSEMBLING" && $5=="LOWER_SILL" && timber==5) raised=1
    }
    END {
        if (bad || installed!=2 || !fold || !carry || !raised || last!=put) exit 1
        print fold, carry
    }
' "$tmp/through.log")
run fold "$fold" "${start[@]}"
run carry "$((carry-fold))" --load "$tmp/fold.castle"
run finish "$((end-carry))" --load "$tmp/carry.castle"
grep -q '^rack: .* FOLDING .* ASSEMBLING ' "$tmp/carry.log"
grep -q '^rack: .* MOVING OUTER_POSTS BEARING ' "$tmp/finish.log"
cmp "$tmp/through.castle" "$tmp/finish.castle"
echo 'The rack reached the working storehouse. Reloads during dismantling and the walk with the posts matched.'
