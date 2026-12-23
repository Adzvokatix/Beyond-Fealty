"""Inspect the actual opening train on the level, diagonal and hillside runs."""
from itertools import combinations, groupby
from pathlib import Path
import math
import sys


def check_loads(path, lines):
    """Follow each physical row load from the rack to its final delivery."""
    left = {"FLY": 7, "POLES": 7, "BLANKETS": 27}
    loads = {(kind, row): "ON_RACK" for kind in left for row in range(1, 8)}
    hands, off = {}, set()
    allowed = {
        "ON_RACK": {"COLLECT_PACK"},
        "COLLECT_PACK": {"LIFT_PACK", "ON_RACK", "DROPPED_PACK"},
        "LIFT_PACK": {"CARRY_PACK", "ON_RACK", "DROPPED_PACK"},
        "CARRY_PACK": {"SET_PACK", "DROPPED_PACK"},
        "SET_PACK": {"IN_CAMP", "DROPPED_PACK", "CARRY_PACK"},
        "DROPPED_PACK": {"COLLECT_PACK"},
        "IN_CAMP": set(),
    }
    # The runner prints rows in pitch order after all hands have
    # moved. A later row may already have lifted in this same tick.
    events = (line for line in lines if line.startswith("pack:"))
    for _, tick in groupby(events, key=lambda line: line.split()[2]):
        records = list(tick)
        for line in records:
            f = line.split()
            kind, row, phase = f[3], int(f[5]), f[6]
            who, n = int(f[8]), int(f[10])
            key = kind, row
            assert phase in allowed[loads[key]], (line, loads[key])
            assert n == (1 if kind != "BLANKETS" else 3 if row == 3 else 4), line
            if phase == "COLLECT_PACK":
                assert 1 <= who <= 18 and who not in hands.values(), line
                if kind != "FLY":
                    previous = "FLY" if kind == "POLES" else "POLES"
                    assert loads[previous, row] == "IN_CAMP", line
                hands[key] = who
                assert len(hands) <= 4, line
            elif phase in ("ON_RACK", "DROPPED_PACK", "IN_CAMP"):
                assert who == 0 and key in hands, line
                del hands[key]
            else:
                assert hands[key] == who, line
            if phase == "CARRY_PACK" and key not in off:
                off.add(key)
                left[kind] -= n
            loads[key] = phase
        for line in records:
            f = line.split()
            assert left[f[3]] == int(f[12]), (line, left)
    assert not hands and not any(left.values()), (path, left, hands)
    assert all(s == "IN_CAMP" for s in loads.values()), (path, loads)
    print(f"{path.name} delivered seven fly sheets, seven sets of poles and 27 blankets in 21 loads.")


def inspect(path):
    teams = {}
    stock = {}
    steps = {}
    riding = set()
    down = set()
    walking = set()
    last = {}
    posts = {}
    moving = set()
    cart_heights = {}
    lines = path.read_text().splitlines()
    check_loads(path, lines)
    for line in lines:
        f = line.split()
        if line.startswith("train:"):
            assert list(map(int, f[2::2])) == [3, 3, 5, 27], line
        elif line.startswith("freight:"):
            stock[f[1]] = f[2]
            assert f[-1] == "TRUE", line
            capacity = (360000, 2600, 260) if f[2] == "LONG_CART" else (300000, 1400, 200)
            assert all(0 < int(n) <= limit for n, limit in zip(f[4:9:2], capacity)), line
        elif line.startswith("tether:"):
            tick, horse, cart = map(int, f[2:7:2])
            post = complex(float(f[8]), float(f[9]))
            posts.setdefault(tick, {})[horse] = cart, post, float(f[10]), float(f[12])
        elif line.startswith("mount:"):
            t, horse, cart, member = map(int, f[2:9:2])
            pos = complex(float(f[10]), float(f[11]))
            if t == 1:
                assert cart == (horse if horse <= 3 else 0), line
                assert member == {4: 26, 5: 27}.get(horse, 0), line
            if cart or member:
                moving.add((t, horse))
            if member:
                assert (horse, member, f[13]) in [(4, 26, "PRIEST"), (5, 27, "LORD")], line
                progress = float(f[15])
                assert 0 <= progress <= 1 and abs(float(f[17]) - .78 * progress) < .003, line
                assert horse not in walking, line
                (down if progress else riding).add(horse)
            elif horse in riding:
                walking.add(horse)
            if horse in last and member:
                assert abs(last[horse] - pos) < 2.1, line
            last[horse] = pos
            steps.setdefault(t, {})["horse", horse] = pos
        elif line.startswith("train cart:"):
            t, k, by = map(int, (f[3], f[5], f[11]))
            assert f[7] == "TRUE" and (f[17] == "TRUE") == (k == 3), line
            if f[9] == "TRUE" or by:
                moving.add((t, -k))
            if t == 1:
                assert f[9] == "TRUE" and by != 0 and by not in teams.values(), line
                teams[k] = by
            if t == 3200:
                assert f[9] == "FALSE" and by == 0, line
            steps[t]["cart", k] = complex(float(f[13]), float(f[14]))
            cart_heights[t, k] = float(f[15])
    assert set(teams) == {1, 2, 3} and 3200 in steps, path
    assert stock == {"PROVISIONS": "HANDY_CART", "IMPLEMENTS": "HANDY_CART", "BAGGAGE": "LONG_CART"}
    assert riding == down == walking == {4, 5}, path
    minimum = math.inf
    for t, seen in steps.items():
        assert len(seen) == 8
        for (a, p), (b, q) in combinations(seen.items(), 2):
            if a[1] == b[1]:
                continue
            d = abs(q - p)
            if a[1] > 3 or b[1] > 3:
                minimum = min(d, minimum)
                assert d >= 2.0, (path, t, a, b, d)
            if a[0] == b[0] == "cart":
                assert d >= 2.5, (path, t, a, b, d)
    for tick, tied in posts.items():
        assert len({p for _, p, _, _ in tied.values()}) == len(tied), (path, tick, tied)
        for horse, (cart, knot, height, turn) in tied.items():
            assert (tick, horse) not in moving and (tick, -cart) not in moving
            centre = steps[tick]["cart", cart]
            pos = steps[tick]["horse", horse]
            assert abs(height - cart_heights[tick, cart] - 1.095) < .002
            assert abs(abs(knot - centre) - math.hypot(1.02, .53)) < .003, (path, tick, knot)
            assert abs(knot - pos - 2.5 * complex(math.cos(turn), math.sin(turn))) < .003, (path, tick, horse)
    assert set(posts.get(3200, {})) == {1, 2, 3, 4, 5}, (path, posts.get(3200))
    print(f"{path.name} had three teams and both riders, then five leads on separate posts. "
          f"Closest pass to a saddle horse was {minimum:.2f} m.")


for name in sys.argv[1:]:
    inspect(Path(name))
