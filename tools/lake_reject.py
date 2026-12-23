"""Exercise the colony reader with inconsistent lake records inside valid saves."""

import os
from pathlib import Path
from struct import pack, unpack_from
import subprocess
import sys


def refuse(folder, source, name, record, field, replacement):
    original = (folder / f"{source}.castle").read_bytes()
    payload = bytearray(original[:-8])
    if payload.count(record) != 1:
        raise SystemExit(f"{source} has a missing or repeated record for {name}")
    start = payload.index(record) + field
    payload[start:start + len(replacement)] = replacement
    checksum = 14695981039346656037
    for value in payload:
        checksum = ((checksum ^ value) * 1099511628211) & 0xffffffffffffffff
    save = folder / f"invalid-{name}.castle"
    save.write_bytes(payload + pack("<Q", checksum))
    log = save.with_suffix(".log")
    runner = Path(os.environ.get("BIN") or "./bin") / "colony_run"
    with log.open("wb") as output:
        result = subprocess.run(
            [runner, "--seed", "1", "--workers", "2", "--load", save, "--days", "0"],
            stdout=output, stderr=subprocess.STDOUT, check=False,
        )
    if result.returncode <= 0 or not any(
        line.startswith("load failed: no colony in that save") for line in log.read_text().splitlines()
    ):
        raise SystemExit(f"Expected a clean refusal for {name}. See {log}")


def survey(folder):
    first = pack("<fffB7fBB", 1802., 798., 21., 0, 1801.75, 791.25, 21., 1801.75, 789.25, 21., .25, 4, 5)
    second = pack("<fffB7fBB", 1811., 800., 21., 7, 1806.75, 794.75, 21., 1806.75, 793.25, 21., .25, 4, 6)
    row = pack("<4h", 3178, 7194, 7221, 83)
    for name, record, offset, value in (
        ("rotation", second, 12, b"\x08"),
        ("misplaced", first, 0, pack("<f", 1802.25)),
        ("depth", first, 37, pack("<f", float("nan"))),
        ("stream", first, 41, b"\x02"),
        ("other", first, 13, second[13:]),
        ("edge", row, 4, pack("<h", 7220)),
    ):
        refuse(folder, "survey", name, record, offset, value)


def building(folder):
    diagonal = pack("<BB3H4B5H", 0xf1, 0, 0, 0, 0, 0, 0, 1, 1, 3235, 5, 27, 0, 0)
    for name, field, value in (("kind", 0, 0), ("owner", 8, 1), ("grade", 10, 0),
                               ("timber", 14, 4), ("straw", 16, 26), ("spare", 19, 1)):
        refuse(folder, "full", name, diagonal, field, bytes([value]))


def hut(folder, source, worker, blocks):
    # A post can outlast the last catch. Only prefix 154 has the five
    # extra bytes between the worker and the paid house record.
    payload = (folder / f"{source}.castle").read_bytes()
    head = bytes([0xf1, 0, 1, 0, worker])
    tail = pack("<3H4B5H", 0, 0, 0, worker, 1, 1, 1, blocks, 5, 27, 0, 0)
    if head + tail in payload:
        return head + tail, 11
    offset = payload.index(head) + len(head)
    return head + payload[offset:offset+5] + tail, 16


def joinery(folder):
    installed, owner = hut(folder, "complete", 6, 3216)
    for name, field, value in (
        ("flag", 2, 2), ("missing-furniture", 2, 0), ("pause-code", 3, 2),
        ("paused-worker", 3, 1), ("missing-worker", 4, 255),
        ("wrong-worker", 4, 13), ("split-family", owner, 1),
    ):
        refuse(folder, "complete", name, installed, field, bytes([value]))
    # Assign the diagonal hut to the same hunter as the straight one.
    # Remove its resident too, so only the duplicate posting is wrong.
    other, owner = hut(folder, "complete", 10, 3235)
    duplicate = bytearray(other)
    duplicate[4] = 6
    duplicate[owner] = 0
    refuse(folder, "complete", "two-posts", other, 0, duplicate)
    refuse(folder, "fitting", "rack-at-home", bytes([1, 7, 0, 1, 0, 0]), 3, b"\x04")
    trip = bytes([1, 7, 0, 2, 0, 0])
    refuse(folder, "road", "double-delivery", trip, 3, b"\x01")
    refuse(folder, "road", "table-at-hut", trip, 1, b"\x00")
    refuse(folder, "road", "store-job", trip, 1, b"\x03")
    refuse(folder, "road", "second-source", trip, 4, b"\x03")


def member(folder, source, job, states, x, y):
    # Saved member starting at its job byte. Feet, task and the
    # work target are independent fields in the same record.
    data = (folder / f"{source}.castle").read_bytes()
    matches = []
    at = data.find(bytes([job]))
    while 0 <= at <= len(data) - 62:
        if data[at + 13] in states:
            tx, ty = unpack_from("<ff", data, at + 50)
            if abs(tx - x) < .02 and (y is None or abs(ty - y) < .02):
                matches.append(data[at:at + 62])
        at = data.find(bytes([job]), at + 1)
    if len(matches) != 1:
        raise SystemExit(f"Expected one worker at {source}, found {len(matches)}")
    return matches[0]


def fishing(folder):
    partial, owner = hut(folder, "hooks", 6, 3216)
    if owner != 16 or partial[5] != 2:
        raise SystemExit("Expected two occupied hooks and three fish on the line")
    for name, field, value in (
        ("sixth-hook", 5, b"\x06"), ("empty-rack-with-date", 5, b"\0"),
        ("no-date", 6, pack("<I", 0)), ("future", 6, pack("<I", 9000000)),
        ("missing-fish", 5, b"\x01"),
    ):
        refuse(folder, "hooks", name, partial, field, value)
    # The first whole second after the second transfer can find
    # Isabel either approaching the third hook or reaching for it.
    data = (folder / "hooks.castle").read_bytes()
    rod, = (r for step in (16, 17) if (r := pack("<H4BH", 149, step, 6, 0, 0, 2)) in data)
    refuse(folder, "hooks", "missing-lot", rod, 6, b"\0\0")
    refuse(folder, "hooks", "wrong-lot", rod, 6, b"\x03\0")
    refuse(folder, "hooks", "two-permissions", rod, 4, b"\x01\x01")
    refuse(folder, "hooks", "early-return", rod, 2, b"\x09")
    landing = member(folder, "landing", 3, (86,), 1801.75, 789.25)
    refuse(folder, "landing", "off-stand", landing, 1, pack("<f", 1802.25))
    refuse(folder, "landing", "other-water", landing, 54, pack("<f", 788.75))
    next_y = 799.08 if rod[2] == 16 else 799.744
    reaching = member(folder, "hooks", 3, (86,), 1802.90, next_y)
    refuse(folder, "hooks", "wrong-hook", reaching, 50, pack("<f", 1803.12))
    # Last whole second before the pickup, approaching or lifting.
    gathering = member(folder, "collect", 4, (10, 11), 1803.23, None)
    refuse(folder, "collect", "wrong-trade", gathering, 0, b"\x02")
    data = (folder / "dropped.castle").read_bytes()
    # One ground load just before the header for the occupied rack.
    index = data.index(pack("<4H", 154, 153, 152, 151))
    drop = data[index-16:index]
    if drop[:3] != pack("<HB", 155, 1) or drop[-1] != 2:
        raise SystemExit("The carried pair needs its own ground record")
    refuse(folder, "dropped", "empty-drop", drop, 2, b"\0")
    refuse(folder, "dropped", "heavy-drop", drop, 15, b"\x03")
    refuse(folder, "dropped", "lost-location", drop, 3, pack("<f", float("nan")))


if __name__ == "__main__":
    {"survey": survey, "building": building, "joinery": joinery, "fishing": fishing}[sys.argv[1]](Path(sys.argv[2]))
