# Sourced by lake_joinery.sh. Use its actual paid and fitted huts.
# Derive whole-second checkpoints from events in the uninterrupted
# run. An order during a retrieve must respect a committed catch.
check_lake_trips() {
    local start land second lift first porter
    read -r start land second lift first porter < <(awk '
        /^colony: .* tick / && !base {sub(/;.*/, ""); base=$NF}
        /^rod: .* LANDING / && $14==2 && !land {land=$3}
        /^lake rail: .* house 1 hooks 2 porter 0 previous 0/ && !second {second=$4}
        /^lake rail: .* house 1 hooks 1 porter 0 previous 0/ && !first {first=$4}
        /^lake rail: .* house 1 .* held 2$/ && !lift {lift=$4; porter=$12}
        END {print base,land,second,lift,first,porter}
    ' "$tmp/complete.log")
    test "$start" -gt 0 && test "$first" -lt "$second" && test "$porter" -gt 0 || return 1
    # Isabel can fill a second line before Alys has enough daylight.
    # On the following morning the first hut pauses. Follow both
    # racks until the last delivery, including the earlier surplus.
    resume empty rise 360 --later 0.05 pause-hut 1811 800
    expect empty '^lake hooks: house 1 fish 0$'
    expect empty '^lake hooks: house 2 fish 0$'
    # First catch at each lot. No other hand takes a fish between
    # the five lifts, no porter is charged for more than a pair.
    awk '
    /^rod: / {
        if ($6=="LANDING") {
            if (($14==2 && ($8!=6 || $20!=1801.75 || $21!=791.25)) ||
                ($14==3 && ($8!=10 || $20!=1806.75 || $21!=794.75))) exit 1
            ++land[$14]
            ++line[$5]
            ++caught
        }
        if ($6=="HANGING") {
            if ($16!=hand[$14]%5 || $16+$18!=5) exit 1
            ++hand[$14]
        }
        if ($6=="ON_RACK") line[$5]=0
    }
    /^lake rail:/ {
        h=$6
        if ($14>0) {
            if ($12!=carrier[h] || $14!=(rack[h]>1 ? 2 : 1) || $8+$14!=rack[h]) exit 1
            ++trips[h]
        } else if ($8!=rack[h] && ($8!=rack[h]+1 || carrier[h])) exit 1
        if ($10 && carrier[h] && $10!=carrier[h]) exit 1
        carrier[h]=$10
        rack[h]=$8
    }
    /^lake lift:/ {
        if ($3!="CARRY_FOOD" || $4!="RIVER_FISH" || $6<1 || $6>2 || $8>0.1) exit 1
        lifted+=$6
    }
    /^fish supply:/ {total=$4+$6+$8+$10; cooked=$10}
    END {
        for (z=2;z<=3;z++) if (!land[z] || hand[z]!=5*land[z] || !trips[z-1]) exit 1
        if (line[1]+line[2] || !cooked || lifted!=5*caught || total+rack[1]+rack[2]!=5*caught) exit 1
        print caught " lake catches, " cooked " fish in the pot, all " 5*caught " accounted for."
    }' "$tmp/complete.log" "$tmp/through.log" "$tmp/empty.log"

    local during=$(((land-start+19)/20)) partial=$(((second-start+19)/20))
    local before=$(((lift-start-1)/20)) after=$(((lift-start+19)/20))
    resume landing fitting "$((during-fit))"
    resume hooks landing "$((partial-during))"
    resume collect hooks "$((before-partial))"
    resume carried collect "$((after-before))"
    resume drained carried "$((2880-after))"
    expect landing '^rod: .* LANDING .* lake 2 '
    expect hooks '^lake hooks: house 1 fish 2$'
    expect collect "^lake rail: .* house 1 hooks 5 porter $porter "
    expect carried "^lake rail: .* house 1 hooks 3 porter [0-9]+ previous $porter held 2$"
    cmp "$tmp/complete.castle" "$tmp/drained.castle"
    echo 'Reloading on the line, between hooks and either side of pickup preserved the final save.'

    # Stop before the hook, after it and after the first transfer.
    local watch=$((during-8))
    resume watching fitting "$((watch-fit))"
    resume cancel watching 120 --later 0.05 pause-hut 1802 798
    expect cancel '^rod: .* REELING_IN '
    expect cancel '^lake hooks: house 1 fish 0$'
    expect cancel '^fish supply: stored 0 carried 0 carts 0 pot 0$'
    resume ordered landing 50 --later 0.01 pause-hut 1802 798
    expect ordered '^lake post: house 1 paused TRUE '
    expect ordered '^lake rail: .* house 1 hooks 5 '
    resume reassigned hooks 110 --later 0.01 job 6 Porter
    expect reassigned '^lake rail: .* house 1 hooks 5 '
    expect reassigned '^rod: .* ON_RACK '
    echo 'Withdrawing the order before the hook gave nothing. Pausing or changing work later kept the catch.'

    resume fallen hooks 2 --later 0.01 strike-down 6
    expect fallen '^rod: .* DROPPED .* lake 2 hooks [23] '
    resume recovered fallen 240
    expect recovered '^rod: .* PICKING_UP .* lake 2 '
    expect recovered '^lake rail: .* house 1 hooks 5 '
    expect recovered '^rod: .* ON_RACK '
    resume rescued hooks 242 --later 0.01 strike-down 6
    cmp "$tmp/rescued.castle" "$tmp/recovered.castle"

    resume dropped carried 2 --later 0.01 strike-down "$porter"
    expect dropped '^fish dropped: count 2 at '
    resume brought dropped 240
    if grep -q '^fish dropped:' "$tmp/brought.log"; then
        echo 'No porter recovered the dropped pair'
        return 1
    fi
    resume brought_once carried 242 --later 0.01 strike-down "$porter"
    cmp "$tmp/brought_once.castle" "$tmp/brought.castle"
    echo 'The unfinished line and the dropped pair both reached another worker on reload.'
}
check_lake_trips
