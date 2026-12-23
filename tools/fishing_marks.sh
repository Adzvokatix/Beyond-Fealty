#!/usr/bin/env bash
# A real designation, a second one, a hole in the numbering and an
# early restart while the crew is setting up the square.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Fishing logs and saves kept in $tmp" >&2' ERR

run () {
    local name=$1 days=$2
    shift 2
    "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --time 7 --days "$days" "$@" \
        --save "$tmp/$name.castle" >"$tmp/$name.log" 2>&1 ||
        { tail -9 "$tmp/$name.log"; return 1; }
}

start=(--world-deer --households --square 1222 1050 0)
marks=(--later 0.1 fishing 1231 1004 --later 0.2 fishing 1231 1004
       --later 0.3 fishing 1220 999 --later 0.4 fishing 1222 1050
       --later 0.5 no-fishing 1231 1004 --later 0.6 no-fishing 1231 1004)
run full 0.25 "${start[@]}" "${marks[@]}" --later 3.5 fishing 1231 1004 &
first=$!
run holes 0.125 "${start[@]}" "${marks[@]}"
run again 0.125 --load "$tmp/holes.castle" --later 0.5 fishing 1231 1004
wait "$first"
cmp "$tmp/full.castle" "$tmp/again.castle"
grep -q 'fishing bank 1 marked for 2' "$tmp/holes.log"
grep -q 'fishing bank 2 marked for' "$tmp/holes.log"
grep -q 'fishing withdrawn at bank 1' "$tmp/holes.log"
grep -q 'Another fishing ground uses this casting space' "$tmp/holes.log"
grep -q 'Choose a spot beside a stream or river' "$tmp/holes.log"
test "$(grep -c 'fishing refused' "$tmp/holes.log")" -eq 3
test "$(grep -c '^fishing: bank' "$tmp/holes.log")" -eq 1
grep -q '^fishing: bank 2 at 1220.00 999.00' "$tmp/holes.log"
grep -q '^fishing: bank 1 at 1231.00 1004.00 with 2 places' "$tmp/again.log"
grep -q '^  cast 1 STREAM from 1231.75 1003.75 .* READY' "$tmp/again.log"
# At 615 seconds Isabel has reserved one pole, leaving the second
# on the rack. Exercise a drop without killing a resident in the test.
run onepost 0.427083333333333 "${start[@]}" --later 0.1 fishing 1231 1004
# A corrupt order must fail before the host asks for its terrain.
python3 - "$tmp" <<'PY'
from pathlib import Path
import struct
import sys

folder = Path(sys.argv[1])
def write(name, payload):
    # A valid envelope makes each case reach the colony reader.
    checksum = 14695981039346656037
    for value in payload:
        checksum = ((checksum ^ value) * 1099511628211) & 0xffffffffffffffff
    (folder / (name + ".castle")).write_bytes(payload + struct.pack("<Q", checksum))

saved = (folder / "full.castle").read_bytes()
header = struct.pack("<HBBffB", 147, 2, 1, 1231., 1004., 2)
if saved.count(header) != 1:
    raise SystemExit("missing bank record")
first = saved.index(header) + len(header)
second_id = first + 2 * struct.calcsize("<7fBB")
if saved[second_id] != 2:
    raise SystemExit("missing second bank")
for name, offset, bad in (
        ("bad_count", first - 1, b"\x03"),
        ("bad_float", first + 12, struct.pack("<f", float("nan"))),
        ("bad_water", first + 28, b"\xff"),
        ("same_bank", second_id, b"\x01")):
    write(name, saved[:offset] + bad + saved[offset + len(bad):-8])

data = (folder / 'onepost.castle').read_bytes()
# First rod reserved at the rack by Isabel, second still on the post.
header = struct.pack('<H4B', 149, 1, 6, 1, 2) + bytes(28)
if data.count(header) != 1:
    raise SystemExit("expected one open rod record")
slot = data.index(header) + 18
for name, state, hand, bank, place, x, y, z in [
    ("fallen", 11, 0, 0, 0, 1224.25, 1048.25, 16.25),
    ("bad_hand", 1, 6, 1, 1, 0, 0, 0),
    ("bad_loan", 11, 0, 1, 1, 1224.25, 1048.25, 16.25),
    ("bad_drop", 11, 0, 0, 0, float('nan'), 1048.25, 16.25),
]:
    record = struct.pack('<4B3f', state, hand, bank, place, x, y, z)
    payload = data[:slot] + record + data[slot+16:-8]
    write(name, payload)
PY
for bad in bad_count bad_float bad_water same_bank bad_hand bad_loan bad_drop; do
    if "${BIN:-./bin}/colony_run" --seed 1 --workers 2 --load "$tmp/$bad.castle" --days 0 \
        >"$tmp/$bad.log" 2>&1; then
        echo "FAIL accepted $bad" >&2
        exit 1
    fi
    grep -q '^load failed: no colony in that save' "$tmp/$bad.log"
done
echo 'PASS rejected invalid banks, double assignment and invalid drops'
run rescued 0.0625 --load "$tmp/fallen.castle" --fishing-stats --later 0 no-fishing 1231 1004
awk '
    /^rod:/ && $5==2 {
        if ($6=="DROPPED") { x=$16; y=$17; found++ }
        if ($6=="TO_DROPPED") who=$8
        if ($6=="PICKING_UP") {
            d=($16-x)^2+($17-y)^2
            if (!who || $8!=who || d<0.25 || d>0.50 || $18!=16.25) bad++
            lifted++
        }
        if ($6=="PUTTING_BACK" && $8==who) placed++
        if ($6=="ON_RACK" && !$8) home++
    }
    /^fish:|^catch:/ { bad++ }
    END { if (bad || found!=1 || lifted!=1 || placed!=1 || home!=1) exit 1 }
' "$tmp/rescued.log"
echo 'PASS a worker crouched beside the fallen pole and returned it once'
grep -E 'fishing: bank|^  cast|^state:' "$tmp/full.log"
echo 'PASS overlapping and inland casts refused, withdrawal kept the other bank and a reload restored it'
rm -rf "$tmp"
