#!/bin/bash
# Continue lake_winter's real paid, staffed pair of huts from autumn.
set -euo pipefail
autumn=$(realpath "$1")
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Winter delivery runs kept in $tmp" >&2' ERR
python3 -B -u - "$autumn" "$tmp" "${BIN:-./bin}/colony_run" "${CASTLE_RUN_WORKERS:-2}" <<'PY'
from pathlib import Path
from struct import pack
import re
import subprocess
import sys

sys.path.insert(0, 'tools')
from lake_reject import hut, member, refuse

autumn, tmp, runner, workers = sys.argv[1:]
folder = Path(tmp)
posts = {1: 6, 2: 10}
porters = (1, 2, 13, 14)

def check(ok, why):
    if not ok:
        raise SystemExit('FAIL ' + why)

def one(text, pattern):
    hits = re.findall(pattern, text, re.M)
    check(len(hits) == 1, f'expected one {pattern}, got {hits}')
    return hits[0]

def save(name):
    return folder / (name + '.castle')

def play(name, start, seconds, *orders, alive=27):
    log = folder / (name + '.log')
    args = [runner, '--seed', 1, '--workers', workers, '--time', 7, '--log-hours', 2,
            '--who', '--fishing-stats', '--hunting-stats', '--days', f'{seconds/1440:.12f}',
            '--load', save(start) if start else autumn, *orders, '--save', save(name)]
    with log.open('w') as out:
        status = subprocess.run(list(map(str, args)), stdout=out, stderr=subprocess.STDOUT)
    text = log.read_text()
    check(status.returncode == 0 and save(name).is_file() and 'state: ' in text, f'{name}\n{text[-500:]}')
    check(re.findall(r'^colony: \d+ in the band, (\d+) living', text, re.M)[-1:] == [str(alive)], name)
    if start:
        check(re.findall(r'^float: tick \d+ lake (\d+ \w+)', text, re.M) == ['2 frozen', '3 frozen'],
              name + ' needs both frozen floats')
        check('rod: tick' not in text, name + ' started a fresh trip on ice')
    return text

def hooks(text):
    return [int(one(text, f'^lake hooks: house {h} fish ([0-5])$')) for h in posts]

def supply(text):
    # The cook may be walking with fish from an earlier catch.
    stock = one(text, r'^fish supply: stored (\d+) carried (\d+) carts (\d+) pot (\d+)$')
    loose = sum(map(int, re.findall(r'^fish dropped: count (\d+) at ', text, re.M)))
    on_hand = int(one(text, r'^fish reserve: choices \d+ on hand (\d+)$'))
    check(on_hand == sum(map(int, stock[:3])) + sum(hooks(text)) + loose, 'double count or lost fish')
    return on_hand + int(stock[3])

def active(text):
    for h, worker in posts.items():
        one(text, f'^lake post: house {h} paused FALSE worker {worker} .* AS_FISHER home {h} owner {worker} pallet TRUE$')
    check(not re.search(r'^hunt: .* hand (6|10) ', text, re.M), 'posted fisher left to hunt')

def jobs(hour, job):
    return [arg for worker in porters for arg in ('--later', hour, 'job', worker, job)]

# Keep both fishers working on open water. All four handlers change
# jobs, so each final batch stays on the hooks until the first freeze.
ice = play('ice', None, 4200, *jobs(48, 'Gatherer'))
check(ice.count('is now gatherer') == 4, 'withdraw the porters')
last = ice.rsplit('is now gatherer', 1)[1]
check(not re.search(r'^lake rail: .* porter [1-9]', last, re.M), 'early pickup on open water')
for z in (2, 3):
    landing = int(one(last, rf'^rod: tick (\d+) .* LANDING .* lake {z} '))
    freeze = int(one(last, rf'^float: tick (\d+) lake {z} frozen '))
    check(landing < freeze, 'catch must predate ice')
active(ice)
check(hooks(ice) == [5, 5], 'expected two full racks')
total = supply(ice)

def winter(name, start, seconds, *orders, **opts):
    text = play(name, start, seconds, *orders, **opts)
    check(supply(text) == total, name + ' fish balance')
    return text

def trips(text, shared=False):
    # A new claim cannot replace a worker on the way. Only that worker
    # may remove fish. Verify the visible lift against each debit.
    first = {}
    raised = []
    for h, owner in posts.items():
        rack, worker = 5, 0
        for line in text.splitlines():
            if not line.startswith('lake rail:'):
                continue
            tick, house, left, claimant, previous, held = map(int, line.split()[3::2])
            if house != h:
                continue
            check(worker == previous, 'lost a claim')
            if held:
                check(worker and not claimant and held == min(rack, 2), 'bad pickup')
                first.setdefault(h, tick)
                raised.append(held)
            elif claimant:
                check(not worker and (claimant == owner or (shared and claimant in porters)), 'wrong carrier')
                if shared and rack == 5:
                    check(claimant in porters, 'porter must already be on the way')
            else:
                check(not worker, 'interrupted trip')
            check(left + held == rack, 'wrong hook count')
            rack, worker = left, claimant
        check(rack == worker == 0, 'unfinished catch')
    lifts = re.findall(r'^lake lift: CARRY_FOOD RIVER_FISH count ([12]) raised (\S+)$', text, re.M)
    check(sorted(int(n) for n, _ in lifts) == sorted(raised) and all(0 <= float(p) <= .1 for _, p in lifts),
          'visible fish differ from pickup')
    return first[1]

day = winter('day', 'ice', 970)
active(day)
lift = trips(day)
one(day, r'^fish supply: stored \d+ carried 0 carts 0 pot \d+$')
start = int(re.findall(r'^colony: .* tick (\d+);', ice, re.M)[-1])
before = (lift - start - 1) // 20
check(0 < before < 969, 'first lift outside day')
hold = winter('hold', 'ice', before)
check('lifting fish off the hooks' in hold and hooks(hold) == [5, 5], 'missed lift')
carry = winter('carry', 'hold', 1)
one(carry, r'^lake rail: .* house 1 hooks 3 porter 0 previous 6 held 2$')
check(re.search(r'^household: .* member 6 .* WALKING taking 2 fish to the stockpile', carry, re.M), 'load in hand')
winter('resumed', 'carry', 969 - before)
check(save('resumed').read_bytes() == save('day').read_bytes(), 'reload across lift')
print(f'Both fishers delivered 2+2+1 at their own posts. Reload matched across tick {lift}.')

shared = winter('shared', 'ice', 300, *jobs(0, 'Porter'))
active(shared)
trips(shared, shared=True)
pause = ('--later', 0, 'pause-hut', 1802, 798)
job = ('--later', 0, 'job', 6, 'Gatherer')
closed = winter('closed', 'hold', 175, *pause)
check('house 1 paused TRUE worker 0 owner 0' in closed and hooks(closed)[0] == 5, 'paused during lift')
away = winter('away', 'hold', 160, *job)
check('Isabel is now gatherer' in away and 'house 1 paused FALSE worker 9 Roger AS_FISHER' in away
      and 'house 1 hooks 3 porter 0 previous 9 held 2' in away, 'new worker could not use released claim')

# Probe remaining space with the runner's supply-wood fixture. A
# reserved staging place holds twenty logs when it becomes free.
fill = ('--later', 0, 'supply-wood', 50000)
full = winter('full', 'ice', 530, *fill, '--later', 1, 'supply-wood', 50000)
active(full)
check('logs put into stores 0' in full and hooks(full) == [5, 5]
      and not re.search(r'^lake rail: .* porter [1-9]', full, re.M), 'left despite full store')
kept = winter('kept', 'carry', 1, *pause, *job, *fill)
check(re.search(r'^household: .* member 6 .* GATHERER .* WALKING taking 2 fish', kept, re.M), 'lost delivery')
landed = winter('landed', 'kept', 310)
check('house 1 paused TRUE worker 0 owner 0' in landed and hooks(landed) == [3, 0]
      and 'carried 0 carts 0 pot' in landed, 'reload changed paused delivery')
released = winter('released', 'carry', 1, '--later', 0, 'strike-down', 6, *fill, alive=26)
space = r'^later, .* logs put into stores (\d+)$'
check(int(one(released, space)) - int(one(kept, space)) == 20, 'one staging place should be released')
check('fish dropped: count 2 at ' in released, 'missing dropped fish')
drop = winter('drop', 'carry', 2, '--later', 0, 'strike-down', 6, alive=26)
back = winter('back', 'drop', 310, '--later', 0, 'job', 1, 'Porter', alive=26)
check('fish dropped: count 2 at ' in drop and 'fish dropped:' not in back and hooks(back) == [0, 0],
      'porter did not recover the fallen pair')

# Keep the save otherwise legal while removing both the post and
# the household assignment underneath the active hook claim.
record, owner = hut(folder, 'hold', 6, 3216)
vacant = bytearray(record)
vacant[4] = vacant[owner] = 0
refuse(folder, 'hold', 'vacant', record, 0, vacant)
worker = member(folder, 'hold', 3, (10, 11), 1803.23, None)
refuse(folder, 'hold', 'job', worker, 0, b'\x02')
refuse(folder, 'hold', 'hook', worker, 50, pack('<f', 1803.33))
source = pack('<3H', 1802 * 4, 798 * 4, 21 * 4)
refuse(folder, 'hold', 'other-lot', source, 0, pack('<3H', 1811 * 4, 800 * 4, 21 * 4))
print('PASS winter deliveries, active porters, pause, job change, full stores, lost carrier and recovery')
PY
