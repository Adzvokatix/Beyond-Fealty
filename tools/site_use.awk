# Check the actual hovel receiving the first diverted load, or the
# camp dwelling in lumber_yard.sh. The runner counts blueprint pieces
# independently of the site's balance. Wood and straw cost 96 and 64
# blocks per unit. A partial log is shown as one board per 16 blocks.
function reject(why) {
    print "FAIL:", why, $0
    bad=1
    exit 1
}
function pieces(n, word) {
    if (n) label=label (label ? ", " : "") n " " word (n==1 ? "" : "s")
}
BEGIN { if (camp) house=1 }
/^cargo:/ && !house && $5=="UNLOAD_CART" && $36=="WOOD" && $40=="site" { house=$41 }
/^site use:/ && $5==house {
    if ($27!="gable" || $8*96!=$10+$12+$14+$16 || $18*64!=$20+$22+$24+$26)
        reject("unbalanced site")
    if ($10+$12<wood || $20+$22<straw) reject("work went backwards")
    wood=$10+$12
    straw=$20+$22
    if ($6=="STANDING") {
        if ($14 || $24 || $16<0 || $16>=96 || $26<0 || $26>=64 || $29 ||
            !$10 || !$22 || (camp ? !$12 : !$20) || !trim || straw!=trim)
            reject("missing work, excess offcuts or a second charge for dressing")
        done=1
        print "House", house, "used", wood, "timber blocks and", straw, "straw blocks, leaving", $16, "and", $26, "offcuts."
    } else if ($16 || $26) reject("material lost during construction")
    if ($6=="TRIMMING") trim=straw
    if (!camp && $6=="GROUND" && $8==5 && $14==480) full=1
    if ($6=="FRAMING" && (!camp || $28)) {
        spare=$14-$28
        if (spare<0) reject("unfunded gable")
        label=""
        pieces(int(spare/96),"log")
        pieces(int((spare%96+15)/16),"board")
        if (!camp) pieces(int(($24+383)/384),"straw tie")
        if (label && ($29!=(camp ? "back" : "door") || substr($0,length($0)-length(label)+1)!=label))
            reject("wrong building supplies on the house sheet")
        if ($28 && !reserved) count++
        if (label && spare%96) split_log=1
    }
    reserved=$28
}
END {
    if (bad || !done || !split_log || (camp ? count<2 : !full)) {
        if (!bad) print "FAIL: missing delivery, partial log, gable reservation or finished house in", FILENAME
        exit 1
    }
}
