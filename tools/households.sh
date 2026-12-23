#!/bin/bash
# The retinue at the square before the first specialised yard.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Household logs kept in $tmp" >&2' ERR
run() {
    local name=$1
    shift
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 "$@" --log-hours 6 --who \
        --tool-stats --duty-stats --save "$tmp/$name.castle" > "$tmp/$name.log" 2>&1 ||
        { tail -5 "$tmp/$name.log"; return 1; }
}

# Try to give the child, priest and lord tools. All three orders must
# be refused, leaving the same state as an uninterrupted, unforced run.
start=(--households --square 1222 1050 0)
run full "${start[@]}" --days 2 --hands-stats --water-stats &
full=$!
run night "${start[@]}" --job 19 hunter --job 26 cook --job 27 forester --days 0.75 --turn-stats --tent-stats --caravan-stats
run morning --load "$tmp/night.castle" --days 1.25
wait "$full"
run slant --households --square 1222 1050 1 --turn-stats --tent-stats --caravan-stats --days 0.75 &
slant=$!
run band --square 1222 1050 0 --days 0.75 --hands-stats
wait "$slant"
cmp "$tmp/full.castle" "$tmp/morning.castle"
grep -q '^food: day 19 7.0 h:' "$tmp/full.log"
grep -q '^beds: 27 of 27 have one,' "$tmp/morning.log"
grep -q '^retinue: 15 households, 27 living, 18 workers, 5760 food points per day,' "$tmp/morning.log"
# During a lift the parcel is still recorded on the cart. Hands acquire
# the load on completion. The interpolated pose may already be at
# its endpoint. Verify the actual handover on the next simulation tick.
awk '
    /^parcel:/ {
        if ($7<0 || $7>1 || $13!=1 || $15<$6 || $17!=0) bad++
        if ($5=="RATION_BREAD" && $6==120) bread++
        if ($5=="SEED_GRAIN" && $6==30) grain++
    }
    /^unloaded:/ {
        if ($7<=0 || $9-$11!=$7 || $13!=$6 || $14!=$7) bad++
        off[$6]+=$7
    }
    END {if (!bread || !grain || off["RATION_BREAD"]!=720 || off["SEED_GRAIN"]!=60 ||
             off["VEGETABLE_SEED"]!=20 || bad) exit 1}
' "$tmp/full.log"
# Count rack places and outstanding loans together.
awk '
    /^kit:/ {
        n=0
        for(i=7;i<=NF;i++) if ($i ~ /^[0-9]+,?$/) n++
        kit[$2]=n
    }
    END {if (kit["AXE"]!=4 || kit["BOW"]!=3 || kit["LADLE"]!=1 || kit["BUILDERS_ROLL"]!=6) exit 1}
' "$tmp/night.log"

awk '
    /^household:/ && !seen[$4]++ {
        h=$2
        if ($6=="CORE_SERF") adults[h]++
        if ($6=="WORKING_SPOUSE") spouses[h]++
        if ($6=="YOUNG_CHILD") children[h]++
        if ($6=="PRIEST") priests++
        if ($6=="LORD") lords++
        if ($6=="CORE_SERF" || $6=="WORKING_SPOUSE") {
            if ($7=="UNASSIGNED") bad++
            work[$7]++
        } else {
            if ($7!="UNASSIGNED") bad++
            exempt[$4]=1
        }
    }
    /^duty:/ && $4 in exempt {
        if ($7!="EMPTY" || $9!="EMPTY" || $11!="EMPTY" || $12 ~ /CHOPPING|PICKING|AIMING|STIRRING/) bad++
        if ($12 ~ /^EATING/) ate[$4]=1
        if ($12=="SLEEPING") slept[$4]=1
    }
    END {
        for(h=1;h<=13;h++) {
            if (adults[h]!=1) bad++
            if (spouses[h]==1 && children[h]==1) three++
            else if (spouses[h]==1 && children[h]==2) four++
            else if (!spouses[h] && !children[h]) single++
            else bad++
        }
        if (three!=3 || four!=2 || single!=8 || priests!=1 || lords!=1 || length(seen)!=27 ||
            work["FORESTER"]!=4 || work["HUNTER"]!=3 || work["COOK"]!=1 ||
            work["GATHERER"]!=6 || work["PORTER"]!=4 || length(ate)!=9 || length(slept)!=9 || bad) {
            print "FAIL: families of three and four, singles, eating, sleeping, errors",three,four,single,length(ate),length(slept),bad
            exit 1
        }
    }
' "$tmp/full.log"
echo 'Five families, eight single serfs, priest and lord. All 27 have bedding. Eighteen workers share one kit.'
echo 'A night save with three refused job orders reached the same morning as uninterrupted play.'

# A 19-tick reach can fit between two whole-second samples. Check the
# stroke and the transfer at tick resolution. For the replay use the
# last actual return reach visible on a save boundary before night.
when=$(awk '
    /^hands:/ && $5=="RETURN_TOOL" && $NF=="LADLE" && $2<1080 {sample[$4]=$2}
    /^kitchen:/ && $5=="STIR_POT" && $6=="LADLE" {
        if (!cook) cook=$4
        if ($4==cook && borrowed && asleep) next_batch=1
    }
    /^exchange:/ && $4==cook && $6=="LADLE" {
        if ($5=="RETURN_TOOL" && !asleep) giving=$3
        if ($5=="TAKE_TOOL" && asleep) taking=$3
    }
    /^holding:/ && $4==cook && $6=="LADLE" {
        if ($5=="RETURNED" && giving && $3>giving && !asleep) hook=$3
        if ($5=="TOOK" && taking && $3>taking && asleep) borrowed=1
    }
    /^duty:/ && $12=="SLEEPING" && $2<1200 {
        if ($9!="EMPTY" || $11!="EMPTY") bad++
        if ($5==cook && hook && $2*20>hook) asleep=1
    }
    END {if (!asleep || !next_batch || !sample[cook] || bad) exit 1; print sample[cook]}
' "$tmp/full.log")
grep -Eq '^kit: LADLE service after [0-9]+, rack [1-9][0-9]*$' "$tmp/night.log"
awk '
    /^holding:/ && $5=="RETURNED" && $NF=="SICKLE" {returned[$4]=1}
    /^duty:/ && $12=="SLEEPING" {
        if ($9!="EMPTY" || $11!="EMPTY") bad++
        if (returned[$5]) safe++
        slept[$4]=1
    }
    END {if (length(slept)!=13 || !safe || bad) exit 1}
' "$tmp/band.log"
days() { awk -v s="$1" 'BEGIN {printf "%.12f",s/1440}'; }
# Interrupt the procession twice. The second save catches the lord
# stepping down, while the priest is still riding and the carts are laden.
down=$(awk '/^mount: .* LORD down / && $16 > .1 && $16 < .95 {print $3/20;exit}' "$tmp/night.log")
test -n "$down" && (( down > 5 ))
run riding "${start[@]}" --days "$(days 5)" --caravan-stats
run landing --load "$tmp/riding.castle" --days "$(days "$((down-5))")" --caravan-stats
# Split again on the return to the carts. At least one horse is still
# walking towards its post while another is already tied.
tie=$(awk '/^tether:/ {print $3/20;exit}' "$tmp/night.log")
test -n "$tie" && (( tie > down ))
run posting --load "$tmp/landing.castle" --days "$(days "$((tie-down))")" --caravan-stats
grep -Eq '^mount: .*rider 27 .*LORD down 0\.[1-9]' "$tmp/posting.log"
grep -Eq '^mount: .*rider 26 .*PRIEST down 0\.000' "$tmp/posting.log"
run arrived --load "$tmp/posting.castle" --days "$(days "$((1080-tie))")" --caravan-stats
awk '/^tether:/ {if (!first) first=$3; if ($3==first) n++} END {exit !(n>0 && n<5)}' "$tmp/arrived.log"
cmp "$tmp/night.castle" "$tmp/arrived.castle"
echo 'The same loads and leads reached camp after saving on horseback, during dismount and at the first tie.'

# Follow individual loads, independent of the worker and the route.
# Break the trip over two saves, first with a worker at the wheels,
# then with both halves being joined. Check the first real water loan.
read -r at_cart at_frame < <(awk '
    BEGIN {
        n=split("PAIL_1 PAIL_2 PAIL_3 PAIL_4 OUTER_POSTS INNER_POSTS SHELF_KIT UPPER_SILL LOWER_SILL ROLL_1 ROLL_2 PICK_BUNDLE SPADE_BUNDLE EDGE_BUNDLE", loads)
    }
    /^rack:/ && $4=="UNLOADING" {
        if ($12!="TRUE" || ($14=="TRUE" && !joining)) bad++
        if ($5=="PAIL_1" && $6=="WAITING" && $10==n && $14=="FALSE" && $16==0 && $18==4) loaded=1
        if ($6=="LIFTING_LOAD" && $5=="PAIL_1") lift=int($3/20)+1
        if ($6=="BEARING") {
            if ($5!=loads[++took] || $10!=n-took || $8<1 || took!=down+1) bad++
            hand=$8
        }
        if ($6=="LOWERING" && ($5!=loads[++down] || $8!=hand)) bad++
        if (down==1 && $5=="PAIL_2" && $16==1 && $18==3) first=$3
        if ($6=="ASSEMBLING" && down==9) joining=int($3/20)+1
    }
    /^rack:/ && $4=="INSTALLED" && $10==0 && $12=="FALSE" && $14=="TRUE" && down==n {free=1}
    END {
        if (bad || !loaded || !lift || !first || !joining || !free || took!=n || down!=n) exit 1
        print lift, joining
    }
' "$tmp/night.log")
awk -v limit="$at_frame" '/^holding: .* TOOK BUCKET$/ && $3<limit*20 {early=1} END {exit !early}' "$tmp/full.log"
run pail "${start[@]}" --days "$(days "$at_cart")" --caravan-stats
run joining --load "$tmp/pail.castle" --days "$(days "$((at_frame-at_cart))")" --caravan-stats
run hooks --load "$tmp/joining.castle" --days "$(days "$((1080-at_frame))")"
cmp "$tmp/night.castle" "$tmp/hooks.castle"
echo 'Four pails, five frame loads and five tool bundles reached the square. The first bucket went to work before assembly.'

# A cup is charged at the beginning of the reach. Interrupt a child
# between dipping and lowering the cup, with part of a pail still open.
sip=$(awk '
    /^sip:/ {
        d=($12-$15)^2+($13-$16)^2
        if (d<.348^2 || d>.752^2 || $10!=++count[$5] || $18!=0) bad++
        if (!at && $5>=19 && $5<=25 && (n+1)%12!=0) at=int($3/20)+1
        n++
    }
    /^cask:/ {if ($4>12 || $6>=12) bad++}
    /^water:/ {if (($3-$5)*12+$7!=$9) bad++; cups=$9}
    END {
        if (bad || !at || at>=1080 || length(count)!=27 || n!=cups) exit 1
        print at
    }
' "$tmp/full.log")
run drinking "${start[@]}" --days "$(days "$sip")" --water-stats
grep -Eq '^sip: tick [0-9]+ member (19|2[0-5]) ' "$tmp/drinking.log"
run resumed --load "$tmp/drinking.castle" --days "$(days "$((1080-sip))")" --water-stats
grep -Eq '^sip: tick [0-9]+ member (19|2[0-5]) .* phase 0\.[0-9]*[1-9]' "$tmp/resumed.log"
cmp "$tmp/night.castle" "$tmp/resumed.castle"
echo 'All 27 drank from the cask. Reloading a child mid-sip used the same water.'
# Follow the first carrier walking with a parcel after two lifts.
lifting=$(awk '/^duty:/ && /WALKING taking 120 bread portions/ && ++n==3 {print $2;exit}' "$tmp/full.log")
test -n "$lifting"
run parcel "${start[@]}" --days "$(days "$lifting")" --turn-stats
awk '/^provision: RATION_BREAD/ && $4>0 && $6==120 && $8>0 {ok=1} END {exit !ok}' "$tmp/parcel.log"
run unloaded --load "$tmp/parcel.castle" --days "$(days "$((1080-lifting))")"
cmp "$tmp/night.castle" "$tmp/unloaded.castle"
awk '
    BEGIN { need["RATION_BREAD"]=720; need["SEED_GRAIN"]=60; need["VEGETABLE_SEED"]=20 }
    /^provision:/ {
        if (!($2 in need) || $4+$6+$8+$10!=need[$2]) bad++
        if ($4==need[$2]) initial[$2]=1
        if (!$4 && !$6 && $8>0) delivered[$2]=1
        if ($2!="RATION_BREAD" && $10!=0) bad++
        if ($2=="RATION_BREAD" && $10>0) ate=1
    }
    /^duty:/ && /bread portions|seed grain|vegetable seed/ {
        if ($9!="EMPTY" || $11!="EMPTY") bad++
    }
    END {
        if (length(initial)!=3 || length(delivered)!=3 || !ate || bad) {
            print "FAIL: loads aboard, delivered, ate, errors",length(initial),length(delivered),ate+0,bad+0
            exit 1
        }
    }
' "$tmp/full.log" "$tmp/parcel.log" "$tmp/unloaded.log" "$tmp/morning.log" "$tmp/slant.log"
echo 'The cart, porters, stores and meals account for all 720 portions. Both seed supplies survived the first night.'
run reaching "${start[@]}" --days "$(days "$when")" --hands-stats
grep -Eq "^hands: $when s .* RETURN_TOOL .* LADLE$" "$tmp/reaching.log"
run asleep --load "$tmp/reaching.castle" --days "$(days "$((1080-when))")"
cmp "$tmp/night.castle" "$tmp/asleep.castle"
echo 'The cook put the ladle back, slept and took it for the next batch. Reloading the reach kept the same night save.'
echo 'The original band returned sickles before sleep. All thirteen were empty-handed.'

# Save while a canvas is off the wagon and again with the first frame
# partly raised. Count from the actual transfer ticks for this layout.
at_rail=$(awk '/^pack: .* FLY row 1 LIFT_PACK/ {print int($3/20)+1; exit}' "$tmp/night.log")
carrying=$(awk '/^pack: .* FLY row 1 CARRY_PACK/ {print int($3/20)+1; exit}' "$tmp/night.log")
raising=$(awk '/^pack: .* POLES row 1 SET_PACK/ {print int($3/20)+3; exit}' "$tmp/night.log")
(( at_rail > 0 && carrying > at_rail && raising > carrying && raising < 1080 ))
run grab "${start[@]}" --days "$(days "$at_rail")" --caravan-stats
run sheet --load "$tmp/grab.castle" --days "$(days "$((carrying-at_rail))")" --caravan-stats
grep -q '^pack: .* FLY row 1 LIFT_PACK .* left 7 ' "$tmp/sheet.log"
run lift --load "$tmp/sheet.castle" --days "$(days "$((raising-carrying))")" --caravan-stats
run pitched --load "$tmp/lift.castle" --days "$(days "$((1080-raising))")" --caravan-stats
grep -q '^pack: .* FLY row 1 CARRY_PACK ' "$tmp/lift.log"
grep -q '^pack: .* POLES row 1 SET_PACK ' "$tmp/pitched.log"
cmp "$tmp/night.castle" "$tmp/pitched.castle"
echo "The first canvas and the rising frame resumed with the same loads, beds and sleepers."

# A new trade must wait for the bundle in hand. Reassign this carrier
# one second after the save and follow the sheet through the handover.
bearer=$(awk '/^pack: .* FLY row 1 CARRY_PACK/ {print $9; exit}' "$tmp/sheet.log")
run change --load "$tmp/sheet.castle" --days "$(days 90)" --caravan-stats \
    --later 0.016666666667 job "$bearer" Forester
awk -v bearer="$bearer" '
    # Other carriers can leave with more canvas during this walk.
    # The rack count belongs to the whole cart. Follow this sheet.
    /^pack: .* FLY row 1 / {
        if ($7=="CARRY_PACK" && $9==bearer && $13==6) carried++
        else if ($7=="SET_PACK" && $9==bearer && carried) set++
        else if ($7=="IN_CAMP" && $9==0 && set) done++
        else bad++
        if ($11!=1) bad++
    }
    /^duty:/ && $4==bearer && !done && ($9!="EMPTY" || $11!="EMPTY") {bad++}
    END {if (bad || carried!=1 || set!=1 || done!=1) exit 1}
' "$tmp/change.log"
echo "The new forester finished the canvas delivery before seeking tools."

# Inspect the actual mat corners, independently of the planner. A small
# gap around each mat leaves blankets clear even at the ends of a row.
check_pallets() {
    python3 - "$tmp/$1.log" "$2" "$3" <<'PY'
from itertools import combinations
import math
import sys

path, x, y = sys.argv[1:]
fire = complex(float(x), float(y))
mats = {}
pitches = {}
families = {}
children = set()
sheaves = 0
total = None
for line in open(path):
    f = line.split()
    if line.startswith("beds:"):
        total = int(f[6])
    if line.startswith("household:") and f[5] == "YOUNG_CHILD":
        children.add(f[3])
    if line.startswith("pitch:"):
        k = int(f[1])
        if k in pitches or not (f[3] == f[5] == f[7]):
            sys.exit(f"Duplicate or partly filled tent {k}")
        pitches[k] = (int(f[3]), complex(float(f[9]),float(f[10])), complex(float(f[12]),float(f[13])))
    if not line.startswith("pallet: member"):
        continue
    i, family = f[2], f[4]
    # A thin pallet uses one sheaf if there is no second one to hand.
    count = int(f[f.index("sheaves")+1])
    if count not in (1, 2):
        sys.exit(f"Member {i} has {count} sheaves on one pallet")
    sheaves += count
    feet = complex(float(f[6]), float(f[7]))
    axis = complex(float(f[9]), float(f[10])) - feet
    axis /= abs(axis)
    if i in mats or f[-1] != "TRUE":
        sys.exit(f"Member {i} has a duplicate, fallback or exposed camp bed")
    mats[i] = (feet - 1.05 * axis, axis)
    families.setdefault(family, []).append(i)

def span(i, axis):
    centre, along = mats[i]
    local = along * axis.conjugate()
    half = 0.98 * abs(local.real) + 0.43 * abs(local.imag)
    mid = (centre * axis.conjugate()).real
    return mid - half, mid + half

if sheaves != total:
    sys.exit(f"Pallets hold {sheaves} sheaves but the colony reports {total}")
if len(mats) != 27 or len(families) != 15 or len(children) != 7:
    sys.exit(f"Found {len(mats)} camp beds for {len(families)} households and {len(children)} children")
for a, b in combinations(mats, 2):
    for axis in (mats[a][1], mats[b][1], mats[a][1] * 1j, mats[b][1] * 1j):
        lo, hi = span(a, axis)
        left, right = span(b, axis)
        if hi < left or right < lo:
            break
    else:
        sys.exit(f"Camp beds {a} and {b} overlap or touch")
if len(pitches) != 7 or sorted(t[0] for t in pitches.values()) != [3]+[4]*6:
    sys.exit("Expected one short pitch at the rack and six full pitches")

# Project each actual mat onto every canvas. A mat belongs under one
# whole roof. Check both faces of each seam and the open firewood side.
under = {}
square = pitches[1][2]
outside = set()
for k, (places, centre, outward) in pitches.items():
    if abs(abs(outward)-1) > .001:
        sys.exit(f"Pitch {k} has no unit heading")
    # A summer pitch must face back to camp from beyond the edge.
    # All other tents keep their places within reach of the fire.
    d = abs(centre - fire)
    if d > 8:
        if not 9 < d < 19 or ((centre-fire)*outward.conjugate()).real < .78*d:
            sys.exit(f"Remote or backwards pitch {k}")
        outside.add(k)
    for x_edge in (-1.07,1.07):
        for y_edge in (-places*.915/2,places*.915/2):
            corner = (centre-fire+outward*complex(x_edge,y_edge))*square.conjugate()
            if k in outside:
                if max(abs(corner.real), abs(corner.imag)) <= 7.5:
                    sys.exit(f"Outlying pitch {k} crosses the edge")
            elif abs(corner.real)+abs(corner.imag) >= 9:
                sys.exit(f"Pitch {k} clips the corner stores")
    row = []
    for i, (p, u) in mats.items():
        local = (p-centre) * outward.conjugate()
        if abs(local.real) <= .004 and abs(local.imag) + .43 <= places*.915/2 and abs(u+outward) < .003:
            if i in under:
                sys.exit(f"Member {i} is under two tents")
            if k not in outside and abs(p + 1.05*u - fire) > 6:
                sys.exit(f"Member {i} beyond the hearth under an open roof")
            row.append(local.imag)
            under[i] = k
    expected = [(i-(places-1)/2)*.915 for i in range(places)]
    if len(row) != places or any(abs(a-b) > .004 for a,b in zip(sorted(row), expected)):
        sys.exit(f"Pitch {k} has irregular bedding {row}")
if len(outside) < 2:
    sys.exit(f"Only {len(outside)} tents beyond the square on open summer ground")
for a, b in combinations(pitches, 2):
    na, pa, ua = pitches[a]
    nb, pb, ub = pitches[b]
    for axis in (ua, ua*1j, ub, ub*1j):
        def reach(n, direction):
            u = direction * axis.conjugate()
            return 1.07*abs(u.real) + n*.915/2*abs(u.imag)
        if abs(((pa-pb)*axis.conjugate()).real) > reach(na,ua)+reach(nb,ub):
            break
    else:
        sys.exit(f"Tents {a} and {b} overlap")
opening = square * complex(1,-1) / math.sqrt(2)
for k,(n,p,u) in pitches.items():
    if abs(u-opening) < .7:
        sys.exit(f"Pitch {k} closes the way to the wood")
for group in families.values():
    if len(group) > 1:
        if len({under[i] for i in group}) != 1:
            sys.exit(f"Family {group} split between tents")
        direction = pitches[under[group[0]]][2]
        row = sorted(group, key=lambda i: (mats[i][0]*direction.conjugate()).imag)
        gaps = [abs(mats[a][0]-mats[b][0]) for a,b in zip(row,row[1:])]
        if any(abs(gap-.915) > .004 for gap in gaps):
            sys.exit(f"A stranger separates members of family {row}")
        if row[0] in children or row[-1] in children or not set(row[1:-1]) <= children:
            sys.exit(f"Children outside their parents in {row}")
print(f"{path.rsplit('/',1)[-1]} at {x}, {y} has 27 separate beds in seven tents, {len(outside)} beyond the square.")
PY
}
check_pallets night 1222 1050
check_pallets slant 1222 1050

# The summer camp yields to a road painted across the eastern tent.
# The family stays in bed until morning. Withdrawing the road
# before then should leave every roll and every pallet where it is.
road=(--later 0.01 road 1230 1044 1250 1044)
run held --load "$tmp/night.castle" "${road[@]}" --days "$(days 90)" --turn-stats --tent-stats
grep -q '^transfer: .* row 1 STRIKE_PITCH asleep TRUE beds 4 ' "$tmp/held.log"
run withdrawn --load "$tmp/held.castle" --later 0.01 remove-path 1237 1044 \
    --days "$(days 30)" --turn-stats --tent-stats
grep -q '^later, .*path removed:' "$tmp/withdrawn.log"
if grep -q 'CARRY_PITCH' "$tmp/withdrawn.log"; then exit 1; fi
diff <(grep -E '^(pitch|pallet):' "$tmp/night.log") <(grep -E '^(pitch|pallet):' "$tmp/withdrawn.log")

# Watch all three loads cross from the clearing into the square.
# Use a ground rebuild during a trip for the mid-move save.
run move --load "$tmp/night.castle" "${road[@]}" --days 1 --turn-stats --tent-stats --caravan-stats
grep -q '^later, .*road planned:' "$tmp/move.log"
split_at=$(awk '
    /^transfer:/ {
        if ($5!=1 || $10!=4) bad++
        if ($6=="CARRY_PITCH") {if ($8!="FALSE") bad++; moving=1}
        if ($6=="KEEP_PITCH" && moving) done++
    }
    /^pack: .* row 1 / && moving {
        if ($13 || $11!=($4=="BLANKETS"?4:1)) bad++
        if ($7=="DROPPED_PACK") {if ($15<1230) bad++; loose[$4]++}
        if ($7=="CARRY_PACK") {start[$4]=$3; worker[$4]=$9}
        if ($7=="SET_PACK") {
            if (!worker[$4] || worker[$4]!=$9 || $15>=1229.5) bad++
            t=600*(int(start[$4]/600)+1)
            if (t<$3) split_tick=t
        }
        if ($7=="IN_CAMP") delivered[$4]++
    }
    END {
        for (kind in loose) if (loose[kind]!=1 || !worker[kind] || delivered[kind]!=1) bad++
        if (bad || !split_tick || length(loose)!=3 || done!=1) exit 1
        print split_tick/20-1080
    }
' "$tmp/move.log")
run crossing --load "$tmp/held.castle" --days "$(days "$((split_at-90))")" --tent-stats
run returned --load "$tmp/crossing.castle" --days "$(days "$((1440-split_at))")" --caravan-stats
grep -q '^pack: .* row 1 CARRY_PACK ' "$tmp/returned.log"
cmp "$tmp/move.castle" "$tmp/returned.castle"
check_pallets move 1222 1050
awk '
    /^pitch:/ && NR==FNR {old[$2]=$10 FS $11}
    /^pitch:/ && NR!=FNR {
        if ($2==1) {
            split(old[1],p)
            if (p[1]<1230 || p[1]>1250 || (p[2]-1044)^2>1 || $10>1229.5) bad++
        } else if (old[$2]!=$10 FS $11) bad++
    }
    /^pallet:/ && NR==FNR {x[$3]=$7; y[$3]=$8; straw[$3]=$13}
    /^pallet:/ && NR!=FNR {
        if ($13!=straw[$3]) bad++
        if ($7!=x[$3] || $8!=y[$3]) {
            if (x[$3]<1230 || $7>=1229.5 || state[$3]!="SLEEPING") bad++
            moved++
        }
    }
    /^household:/ {state[$4]=$16}
    END {exit bad || moved!=4}
' "$tmp/night.log" "$tmp/move.log"
echo 'One row moved in for a road. All four occupants went back to sleep on their original straw.'

# The old site at 1044 needs more than a three-metre bank. Move the yard
# downhill and give it a road across the second tent. The cart can only
# leave for the narrow stand beyond the road once both crews clear it.
east=(--load "$tmp/night.castle" --later 0.01 stockyard-box 1241.5 1041 6
      --later 0.01 road 1230 1055 1250 1055)
run shared "${east[@]}" --days "$(days 510)" --turn-stats --tent-stats --caravan-stats &
shared=$!
# A horse has walked clear of the shafts but has yet to reach the
# standing place. Observe the rest of its walk from that very save.
run aside "${east[@]}" --days "$(days 6)" --tent-stats
run tied_again --load "$tmp/aside.castle" --days "$(days 504)" --tent-stats
wait "$shared"
cmp "$tmp/shared.castle" "$tmp/tied_again.castle"
awk '
    /^camp horses:/ {
        if ($7!=0 || $11<0.049 || $11>0.0502) bad++
        if (NR==FNR && $3==4) loose++
        if (NR!=FNR && $3==5) tied++
    }
    END {if (bad || loose!=1 || tied!=1) exit 1}
' "$tmp/aside.log" "$tmp/tied_again.log"
grep -q '^later, .*stockyard put down: 400 places' "$tmp/shared.log"
grep -q '^later, .*road planned:' "$tmp/shared.log"
awk '
    /^transfer:/ {
        if ($5>2 || $10!=4) bad++
        if ($6=="CARRY_PITCH") lifting[$5]=1
        if ($6=="KEEP_PITCH" && lifting[$5]) ready[$5]=1
    }
    /^pack: .* CARRY_PACK / && lifting[$6] {
        if ($13 || !$9) bad++
        trip[$6,$4]++
        if ($6==2 && $4=="BLANKETS") clear=1
    }
    /^handcart: .* cart 1 / {
        if (!clear || $12!=200) bad++
        if ($7) pulling=1
        else if (pulling && $10>1059) parked=1
    }
    /^tent steps:/ && $11==0 && $13>=0.2 && $15==0 && $17==0 {room=1}
    END {
        for (p in trip) if (trip[p]!=1) bad++
        if (bad || length(trip)!=6 || length(ready)!=2 || !parked || !room) exit 1
    }
' "$tmp/shared.log"
echo 'The stockyard and road cleared two tents and one cart. All five horses ended up tied clear of the canvas. The salt stayed aboard.'

# Keep the later stair off the bedding. At this site the northern
# bank used to cost two family members their beds after the first night.
run hill --households --square 840 840 1 --stockpile-box 831.4 848.6 1 \
    --lumber-yard 831.4 848.6 --later 0.1 housing-pull 819 846 833 860 2 \
    --turn-stats --tent-stats --caravan-stats --days 1.75 &
hill=$!
run rings "${start[@]}" --no-canvas --turn-stats --days 0.75
wait "$hill"
grep -q '^beds: 27 of 27 have one,' "$tmp/rings.log"
if grep -q '^pitch:' "$tmp/rings.log"; then exit 1; fi
check_pallets hill 840 840
python3 tools/caravan_check.py "$tmp/night.log" "$tmp/slant.log" "$tmp/hill.log"
for scene in night slant hill move; do
    awk '
        /^berth:/ && /camp FALSE/ {bad++}
        /^tent steps:/ && $4>0 && $11==0 && $13>=0.2 && $15==0 && $17==0 {seen=1}
        END {exit !seen || bad}
    ' "$tmp/$scene.log"
done
echo 'All three camps kept their beds. Workers cleared the posts, curtains and ropes.'

# Build these lots instantly to isolate occupancy and access from
# construction speed. Every person still has to fetch their own bedding.
lanes=("${start[@]}" --housing-pull 1236 1050 1296 1050 2 --housing-pull 1222 1064 1222 1090 2
       --homes-built --supply straw 54 --turn-stats)
camp=("${start[@]}" --stockpile-box 1203 1050 2 --lumber-yard 1203 1050
      --housing-pull 1196.5 1041 1196.5 1059 2 --housing-pull 1194 1056.5 1212 1056.5 2
      --homes-built --supply straw 54 --turn-stats)
run lane "${lanes[@]}" --days 0.75 &
lane=$!
run camp "${camp[@]}" --days 0.75
wait "$lane"
run waking --load "$tmp/lane.castle" --turn-stats --days 0.5 &
waking=$!
run straight "${lanes[@]}" --days 1.25
wait "$waking"
cmp "$tmp/straight.castle" "$tmp/waking.castle"

check_homes() {
    awk -v expected="$2" -v timber="$3" '
        /^household:/ {
            f=$2
            h=$9
            if ((f in home && home[f]!=h) || (h && h in family && family[h]!=f)) bad++
            home[f]=h
            member[$4]=h
            if (h) {
                family[h]=f
                if ($7=="FORESTER") local_worker[h]=1
                if ($6=="YOUNG_CHILD") child[h]=1
            }
        }
        /^bed: house/ {
            if (member[$5]!=$3 || seen[$5]++ || $11!="TRUE" || !/route FOUND/ || /[1-9][0-9]* points of it in a wall/) bad++
            for (i in x) if (($7-x[i])^2+($8-y[i])^2<0.9^2) bad++
            x[$5]=$7
            y[$5]=$8
        }
        END {
            for (h in family) if (timber && !local_worker[h]) bad++
            for (i in member) if (member[i] && !seen[i]) bad++
            if (bad || length(family)!=expected || !length(child) || length(member)!=27) {
                print "FAIL: residents, occupied houses, households with children, errors",length(member),length(family),length(child),bad
                exit 1
            }
        }
    ' "$tmp/$1.log"
}
check_homes lane 15 0
check_homes camp 2 1
grep -q '^housing: 15 standing, .*0 without a home, 0 households waiting, 27 at home, room for 1 more' "$tmp/lane.log"
grep -q '^housing: 2 standing, .*13 households waiting, .*room for 0 more' "$tmp/camp.log"
echo 'Fifteen households used 15 of 16 lots. All 27 reached separate beds and woke to the same save.'
echo 'Both timber camp houses went to foresters with their households. Thirteen households are waiting.'
rm -rf "$tmp"
