#!/usr/bin/env bash
# Follow real hunters from a designated node. Reload without the survey
# camera, including a stop at full draw and a return with meat in hand.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Hunting logs and saves kept in $tmp" >&2' ERR

run() {
    local name=$1 seconds=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --time 7 --workers 2 --hunting-stats --carcass-stats \
        --days "$(awk -v t="$seconds" 'BEGIN {printf "%.15f", t/1440}')" --log-hours 2 \
        "$@" --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -6 "$tmp/$name.log"; return 1; }
}

# Read every lodge's sheet against the live trips. A name must leave
# it with the trip: at a closure, a kill, a handoff or a new zone number.
sheets() {
    awk '
        BEGIN {
            split("VISITING_LODGE SCOUTING IN_PURSUIT BOW_DRAWN", phase)
            split("walking here/scouting for deer/going after deer/drawing the bow", words, "/")
            for (p in phase) { rank[phase[p]]=p+0; says[phase[p]]=words[p] }
        }
        function compare(   z, h, n, lead, want) {
            for (z in row) {
                n=0
                for (h=1; h<=most; h++) {
                    if (lodge[h]!=z) continue
                    if (!n++ || rank[doing[h]]>rank[doing[lead]]) lead=h
                }
                want=n ? name[lead] " " says[doing[lead]] : "nobody"
                if (n>1) want=want ", " n-1 " more hunter" (n>2 ? "s" : "") " out"
                if (row[z]!=want) {
                    print FILENAME ": tick " tick " zone " z " reads \"" row[z] "\", expected \"" want "\""
                    bad++
                }
            }
        }
        /^hunt:/ {
            if ($3!=tick) compare()
            tick=$3
            lodge[$5]=$8; doing[$5]=$6; name[$5]=$21
            if ($5+0>most) most=$5+0
            if ($8>0 && !($8 in row)) row[$8]="nobody"
        }
        /^lodge:/ {
            z=$5
            sub(/^lodge: tick [0-9]+ zone [0-9]+ /, "")
            row[z]=$0
        }
        END { compare(); exit (bad>0) }
    ' "$1"
}
lot=(1064.25 1159.25)
opening=(--world-deer --households --ground-stacks 31 --square 1222 1050 0
         --later 0.5 stockpile-box "${lot[@]}" 0 --later 0.65 hunting-lodge "${lot[@]}")
# Five days allow for a second successful trip after two missed shots.
run straight 7200 "${opening[@]}" &
first=$!
run outward 1800 "${opening[@]}"
run approach 120 --load "$tmp/outward.castle"
run carrying 120 --load "$tmp/approach.castle"
run resumed 5160 --load "$tmp/carrying.castle"
wait "$first"
cmp "$tmp/straight.castle" "$tmp/resumed.castle"
grep -q '^hunting ground: 2 SCOUT in reach 5 fawns 1 clearing 593' "$tmp/outward.log"
grep -q 'hand 6 VISITING_LODGE lodge 2 clearing 593' "$tmp/outward.log"
grep -q 'hand 6 SCOUTING lodge 2 clearing 593' "$tmp/approach.log"
grep -q 'hand 6 BOW_DRAWN lodge 2' "$tmp/carrying.log"
grep -q 'hand 6 TAKING_HOME .*receiver 1 ' "$tmp/carrying.log"
grep -q 'hand 6 TAKING_HOME .*receiver 1 ' "$tmp/resumed.log"
grep -q '^family: 1 clearing 532 living 5$' "$tmp/resumed.log"
grep -q '^family: 2 clearing 593 living 3$' "$tmp/resumed.log"
grep -q '^salt: .* 2 deer salted, 0 not, 0 lb of meat lost' "$tmp/resumed.log"
grep -q '^colony: 27 in the band, 27 living,.*2 killed with .* 2 hides stored;' "$tmp/resumed.log"

# A local kill or a second hunter taking aim in the same family would
# evade the lodge's authority. Every dressed carcass belongs in zone 1.
awk '
    /^hunt:/ {
        if ($6=="BOW_DRAWN") {
            if ($8!=2 || $12==0 || $18>1100 || $19<1120 || archer) bad++
            archer=$5
        }
        if ($6=="FETCHING_KILL" && $5==6 && !first) {
            if (!hit || $3-hit>120) bad++
            first=1
        }
        if ($6=="DRESSING_KILL") {
            if ($16!=1 || $18<1200 || $19>1100) bad++
            dressed++
        }
    }
    /^bow:/ {
        if (!archer) bad++
        archer=0
        if ($7==1 && !hit) hit=$3
    }
    END {exit (bad || !first || dressed!=2)}
' "$tmp/straight.log"
echo 'PASS a scout met the family, two deer reached the village, three restarts match the direct run'

# Meanwhile two lodges side by side share two families. Read below.
run pair 5760 --world-deer --households --ground-stacks 31 --square 1010 890 0 \
    --later 0.5 stockpile-box 1000 954 0 --later 0.53 stockpile-box 1012 954 0 \
    --later 0.65 hunting-lodge 1000 954 --later 0.68 hunting-lodge 1012 954 &
pair=$!

# The first second after the approach save includes drawing the bow.
# Withdraw before the second simulation second and before the arrow.
run halt 30 --load "$tmp/approach.castle" --later 0.033333 no-hunting-lodge "${lot[@]}"
grep -q 'hand 6 BOW_DRAWN lodge 2' "$tmp/halt.log"
grep -q 'mixed storage at stockpile 2' "$tmp/halt.log"
grep -q '^family: 2 clearing 593 living 5$' "$tmp/halt.log"
awk '/mixed storage at stockpile 2/ { stopped=1 }
     /^bow:/ || (stopped && /^hunt:/ && $8==2) { bad++ }
     END {exit (!stopped || bad)}' "$tmp/halt.log"
echo 'PASS withdrawing permission at full draw stopped the arrow'

# A delivery survives the order. The carrier need no longer be a hunter.
run relieved 60 --load "$tmp/carrying.castle" --later 0.1 no-hunting-lodge "${lot[@]}" --later 0.2 job 6 Gatherer
run home 300 --load "$tmp/relieved.castle"
grep -q 'mixed storage at stockpile 2' "$tmp/relieved.log"
grep -q 'Isabel is now gatherer' "$tmp/relieved.log"
grep -q 'DRESSING_KILL .*receiver 1 ' "$tmp/home.log"
grep -q '^salt: .* 1 deer salted, 0 not, 0 lb of meat lost' "$tmp/home.log"
echo 'PASS a change of trade and withdrawal kept the kill due at the village'
# Exercise a handoff explicitly with the old drop-on-reassignment rule.
# The owner and the order have gone by the time the save is read.
transfer=(--load "$tmp/carrying.castle" --no-kill-home
          --later 0.1 no-hunting-lodge "${lot[@]}" --later 0.2 job 6 Gatherer)
run delivered 1080 "${transfer[@]}" &
second=$!
run dropped 60 "${transfer[@]}"
grep -q '^game: .*deer 1 .* held by 0 at ' "$tmp/dropped.log"
run found 1020 --load "$tmp/dropped.castle" --no-kill-home
wait "$second"
cmp "$tmp/delivered.castle" "$tmp/found.castle"
grep -q '^hunt: .*hand 10 LIFTING_KILL .*prize 1 ' "$tmp/found.log"
grep -q '^hunt: .*hand 10 DRESSING_KILL .*receiver 1 ' "$tmp/found.log"
grep -q '^salt: .* 1 deer salted, 0 not, 0 lb of meat lost' "$tmp/found.log"
echo 'PASS a different hunter collected the same deer after a restart without a lodge, with the same deer movements'

# Meanwhile Isabel loses the job at full draw and Roger takes over.
run swapped 90 --load "$tmp/approach.castle" --later 0.033333 job 6 Gatherer &
swapped=$!

# Join the two sides of a housing gap while Alys is on the way out.
# Both merged strips preceded the lodge, so its index changes twice.
run joining 1860 --world-deer --households --ground-stacks 31 --square 1222 1050 0 \
    --later 0.15 housing-pull 1236 1050 1242 1050 2 \
    --later 0.3 housing-pull 1254 1050 1263 1050 2 \
    --later 0.5 stockpile-box "${lot[@]}" 0 --later 0.65 hunting-lodge "${lot[@]}" \
    --later 30 housing-pull 1240 1050 1256 1050 2
grep -q '^hunt: .* hand 10 VISITING_LODGE lodge 6 clearing 593 ' "$tmp/joining.log"
grep -q '^later, after 30.0 h: .*joined to housing' "$tmp/joining.log"
if grep -q '^hunt: .* hand 10 OFF_HUNT ' "$tmp/joining.log"; then exit 1; fi
run joined 45 --load "$tmp/joining.castle"
grep -q '^hunt: .* hand 10 SCOUTING lodge 4 clearing 593 ' "$tmp/joined.log"
echo 'PASS the same scout reached the same clearing across a housing join and reload'

# What the player reads at the lodge. The survey, the feedback and the
# reserve stay on the sheet around the name.
diff - <(grep -A3 '^lodge 2 | Game in reach ' "$tmp/outward.log") <<'SHEET'
lodge 2 | Game in reach | 5 deer, 1 fawn
lodge 2 | Hunting | A hunter is following this herd
lodge 2 | Hunter | Isabel walking here
lodge 2 | Spare | Last 3 in each family
SHEET
grep -q '^lodge: .* zone 2 Isabel scouting for deer$' "$tmp/approach.log"
grep -q '^lodge: .* zone 2 Isabel drawing the bow$' "$tmp/carrying.log"
grep -q '^lodge: .* zone 6 nobody$' "$tmp/joining.log"
grep -q '^lodge: .* zone 4 Alys scouting for deer$' "$tmp/joined.log"
wait "$swapped"
awk '/Isabel is now gatherer/ { gone=1 }
     /^lodge:/ && gone { if ($6=="Isabel") bad++; if (/ zone 2 Roger walking here$/) taken=1 }
     END {exit (!taken || bad)}' "$tmp/swapped.log"
# The pair must have had a hunter each at one time, and two at one lodge.
wait "$pair"
awk '/^lodge:/ {
         if ($3!=tick && out[2] && out[3]) apart=1
         tick=$3; out[$5]=($6!="nobody")
         if (/, 1 more hunter out$/) together=1
     }
     END {exit (!apart || !together)}' "$tmp/pair.log"
for log in "$tmp"/*.log; do sheets "$log"; done
echo 'PASS each lodge named its own hunters, alone or together, and nobody once a trip ended or changed hands'

# Keep a valid outer save while changing the scout's claim inside it.
python3 - "$tmp" <<'PY'
from pathlib import Path
import struct
import sys

root = Path(sys.argv[1])
source = (root / "outward.castle").read_bytes()[:-8]
claim = struct.pack("<3H", 0, 2, 593)
if source.count(claim) != 1:
    raise SystemExit("missing outward claim")
for name, target, lodge, clearing in [
    ("missing", 0, 0, 593), ("square", 0, 1, 593), ("distant", 0, 2, 532),
    ("empty", 0, 2, 0), ("conflict", 1, 2, 593), ("slot", 65535, 2, 0),
]:
    payload = source.replace(claim, struct.pack("<3H", target, lodge, clearing))
    checksum = 14695981039346656037
    for value in payload:
        checksum = ((checksum ^ value) * 1099511628211) & 0xffffffffffffffff
    (root / (name + ".castle")).write_bytes(payload + struct.pack("<Q", checksum))
PY
for bad in missing square distant empty conflict slot; do
    if "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --load "$tmp/$bad.castle" --days 0 \
        >"$tmp/$bad.log" 2>&1; then
        echo "FAIL accepted $bad" >&2
        exit 1
    fi
    grep -q '^load failed: no colony in that save' "$tmp/$bad.log"
done
echo 'PASS rejected missing, mismatched and out-of-range claims before walking'
grep -E '^(state:|family:|salt:)' "$tmp/resumed.log"
rm -rf "$tmp"
