"""Read the planned and finished stockyard stair from colony_run --yard-map."""
from pathlib import Path
import sys


def check_map(log, count, rise, turn=True):
    steps = {}
    for y, row in enumerate(log.splitlines()):
        if " | " not in row or row.startswith("yard map:"):
            continue
        plan, actual, stone = row.split(" | ")
        for x, mark in enumerate(stone):
            if mark == "S":
                if plan[x] != actual[x] or not plan[x].isdigit():
                    raise ValueError(f"tread at {x},{y} planned {plan[x]} but built {actual[x]}")
                steps[x, y] = int(plan[x])
    if len(steps) != count or set(steps.values()) != set(range(1, rise + 1)):
        raise ValueError(f"found {len(steps)} columns on rows {sorted(set(steps.values()))}, "
                         f"expected {count} reaching row {rise}")
    if turn:
        # At a wrapped corner the lower steps reach further across
        # the yard in both directions, including on a rotated grid.
        def spans(level):
            x, y = zip(*(p for p, z in steps.items() if z == level))
            return max(x) - min(x), max(y) - min(y)

        top, lower = spans(rise), spans(rise - 2)
        if min(lower) == 0 or sum(lower) < sum(top) + 3:
            raise ValueError(f"stair fails to widen round the turn, spans {top} then {lower}")
    # No diagonal shortcut across a hole. Check every shared face,
    # including those between the straight run and the corner.
    todo = [next(iter(steps))]
    seen = set(todo)
    while todo:
        x, y = todo.pop()
        for adj in ((x-1, y), (x+1, y), (x, y-1), (x, y+1)):
            if adj not in steps:
                continue
            if abs(steps[x, y] - steps[adj]) > 1:
                raise ValueError(f"double rise between {(x, y)} and {adj}")
            if adj not in seen:
                seen.add(adj)
                todo.append(adj)
    if len(seen) != count:
        raise ValueError(f"disconnected treads at {steps.keys() - seen}")


if __name__ == "__main__":
    check_map(Path(sys.argv[1]).read_text(), int(sys.argv[2]), int(sys.argv[3]), "--straight" not in sys.argv)
