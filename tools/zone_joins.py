"""Read the finished hillside in zone_edges.sh and the diagonal road in road.sh."""
from pathlib import Path
import re
import sys


def survey(log):
    lines = log.splitlines()
    start = next(i for i, s in enumerate(lines) if s.startswith("ground map 1: block columns"))
    x0, x1, y1, y0, base = map(int, re.findall(r"\d+", lines[start])[1:6])
    labels = lines.index("ground map 1: whose each is")

    def check(u, v, material, row=None):
        # Block centres in the two diagonal directions from the stake at 840,840.
        x = (6719 + v - u) // 2
        y = x + u
        if not (u + v) % 2 or not (x0 <= x <= x1 and y0 <= y <= y1):
            raise ValueError(f"no block at survey coordinates {u},{v}")
        i, j = x - x0 + 2, y1 - y + 1
        got = lines[labels + j][i], base + int(lines[start + j][i], 36)
        if got[0] != material or (row is not None and got[1] != row):
            raise ValueError(f"block {x},{y} ({u},{v}) is {got}, expected {(material, row)}")
        return got[1]

    return check


def direct(log, kind, limit):
    trip = re.search(rf"^try-{kind}: FOUND, .*a way of ([0-9.]+) m", log, re.M)
    if not trip or not 0 < float(trip[1]) <= limit:
        raise ValueError(f"no direct route within {limit} m for {kind}")


def check_road(log):
    check = survey(log)
    # Include the join at the already built square and the diagonal seam
    # down the centre. Each block shares four faces with the next rows.
    laid = {}
    for u in range(34, 108):
        for v in range(-4 + (u + 1) % 2, 7, 2):
            row = check(u, v, "P")
            if any(abs(row - laid.get((u - 1, w), row)) > 1 for w in (v - 1, v + 1)):
                raise ValueError(f"abrupt grade on the road at {u},{v}")
            laid[u, v] = row
    direct(log, "cart out", 14)
    direct(log, "cart back", 14)
    print("Both lanes meet the square without a stair and take a cart each way")


def check_slope(log):
    check = survey(log)
    for v in range(7, 18, 2):
        check(98, v, "S", 83)
        check(100, v, ".", 83)
    check(101, -2, ".", 83)
    # Grass under the old second lift now meets the hillside. Leave the
    # turf intact up there, face the drop farther along the pen, and keep
    # both lifts where the yard still descends into the square.
    check(97, -4, "4", 83)
    check(101, -4, ".", 83)
    check(98, -21, "S", 84)
    check(39, 14, "S", 79)
    check(37, 14, "S", 77)
    edge = re.search(r"^at the edge of the stable .*?, (\d+) bare earth", log, re.M)
    if not edge or int(edge[1]):
        raise ValueError("unfinished facing beside the sloping pasture")
    # A reload reports both the starting work and the final tally.
    walls = re.findall(r"^the stable: .*?its banks' walls (\d+) of (\d+) blocks laid", log, re.M)
    if not walls or int(walls[-1][0]) == 0 or walls[-1][0] != walls[-1][1]:
        raise ValueError("the crew did not complete the pasture walls")
    check(33, -30, "S", 79)
    check(33, -32, "S", 79)

    # The upper course runs across the walk. The middle stays level,
    # and the last tread ends flush with the rest of its row.
    for v, row in [(-27, 79), (-26, 79), (-23, 78), (-22, 78)]:
        for u in range(33 + v % 2, 39, 2):
            check(u, v, "S", row)
    for v in range(-4, 5):
        for u in range(33 + v % 2, 39, 2):
            check(u, v, "S", 77)
    for v, row in enumerate((77, 76, 76, 75, 74), 24):
        for u in range(33 + v % 2, 39, 2):
            check(u, v, "S", row)
    for u in range(33, 42):
        for v in range(33 + u % 2, 40, 2):
            check(u, v, "S", 74 + max(0, u - 38))

    # The pocket between the three banks is paved up to the top step.
    # At the open end leave the loading apron clear of steps.
    for u in range(42, 55):
        check(u, 33 - u % 2, "S", 78)
        for v in range(35 - u % 2, 42, 2):
            check(u, v, "S", 77)
    for u in range(70, 80):
        for v in range(31 + u % 2, 44, 2):
            check(u, v, "P", 79)
        check(u, 45 + u % 2, ".")
    direct(log, "cart out", 5.5)
    direct(log, "cart back", 5.5)

    # A straight front, a widening bevel and a return along the side.
    # Descend one course at a time from the landing to the yard.
    for u in range(52, 59):
        check(u, 45 + u % 2, "S", 77)
    for u, row in [(44, 73), (46, 74), (48, 76), (50, 77), (52, 77), (54, 77)]:
        check(u, 45, "S", row)
    for v, row in [(47, 76), (49, 75), (51, 73), (53, 72), (55, 70)]:
        check(54, v, "S", row)
    direct(log, "plan", 4)
    direct(log, "return", 4)
    print("Stable bank packed, stone up both climbs, direct walks and cart trips both ways")


if __name__ == "__main__":
    (check_road if sys.argv[2:] == ["--road"] else check_slope)(Path(sys.argv[1]).read_text())
