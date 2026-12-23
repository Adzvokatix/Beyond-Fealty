#!/bin/bash
# A player lends the ground to hunters and separately grants a housing
# strip. Compare the draw for one ordinary house from the same roof save.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
tmp=$(mktemp -d)
trap 'echo "Lodge housing logs and saves kept in $tmp" >&2' ERR
python3 -u - "$tmp" "${BIN:-./bin}/colony_run" "${CASTLE_RUN_WORKERS:-2}" <<'PY'
from pathlib import Path
import math
import re
import subprocess
import sys

folder, runner, workers = sys.argv[1:]
folder = Path(folder)

def check(ok, reason):
    if not ok:
        raise SystemExit('FAIL ' + reason)

def save(label):
    return folder / (label + '.castle')

def run(label, hours, start, *orders, living=27):
    args = [runner, '--seed', 1, '--workers', workers, '--time', 7,
            '--days', f'{hours / 24:.12f}', '--site-map', '--turn-stats',
            '--hunting-stats', '--who', '--log-hours', 12, '--save', save(label)]
    if start:
        args += ['--load', save(start)]
    path = folder / (label + '.log')
    with path.open('w') as log:
        status = subprocess.run(list(map(str, [*args, *orders])), stdout=log, stderr=subprocess.STDOUT)
    text = path.read_text()
    check(status.returncode == 0 and save(label).is_file() and 'state: ' in text, label + '\n' + text[-500:])
    check('refused' not in text and f'{living} living,' in text.split('colony:')[-1], label + ' rejected order or unexpected death')
    return text

def occupants(text):
    people = {}
    for family, member, role, job, home in re.findall(
            r'^household: (\d+) member (\d+) \w+ (\w+) (\w+) home (\d+) ', text, re.M):
        people[int(member)] = (int(family), role, job, int(home))
    check(len(people) == 27, 'incomplete household list')
    for family in range(1, 16):
        check(len({home for f, _, _, home in people.values() if f == family}) == 1, f'divided family {family}')
    return {i: p for i, p in people.items() if p[3]}

def family_home(text, waiting=14):
    living = occupants(text)
    check(set(living) == {2, 15, 20, 25} and all(p[0] == 2 and p[3] == 1 for p in living.values()),
          f'expected both parents and their children in the first house, got {living}')
    check(f'{waiting} households waiting' in text.split('housing:')[-1], 'one dwelling must house one household')
    beds = {}
    for row in text.splitlines():
        if row.startswith('bed: house 1 '):
            cols = row.split()
            i, feet = int(cols[4]), tuple(map(float, cols[6:8]))
            check(i not in beds and 'made TRUE route FOUND' in row and not re.search(r'[1-9]\d* points of it in a wall', row), row)
            check(all(math.dist(feet, other) >= .9 for other in beds.values()), 'shared pallet')
            beds[i] = feet
    check(beds.keys() == living.keys(), 'missing family bed')
    return beds

lot = (1203, 1050)
close = ('--later', 0, 'no-hunting-lodge', *lot)
opening = run('open', 2, None, '--world-deer', '--households', '--square', 1222, 1050, 0,
              '--stockpile-box', *lot, 2, '--later', .5, 'hunting-lodge', *lot,
              '--later', .7, 'job', 6, 'Forester', '--later', .8, 'job', 9, 'Porter',
              '--later', .9, 'job', 10, 'Gatherer', '--later', 1, 'job', 15, 'Hunter')
check('hunting lodge designated at stockpile 2' in opening and 'Rose is now hunter' in opening, 'lodge or spouse')
check(not occupants(opening) and 'housing:' not in opening and 'site 1 HOVEL' not in opening, 'lodge granted land')

# The second pull extends the player's first strip. Inspect real
# columns along the door path from housing through the street to the pile.
roof = run('roof', 70, 'open', '--later', 0, 'housing-pull', 1196.5, 1041, 1196.5, 1059, 2,
           '--later', .2, 'housing-pull', 1194, 1056.5, 1212, 1056.5, 2,
           '--column', 4825, 4229, '--column', 4825, 4228, '--column', 4825, 4219)
check(re.findall(r'housing pulled: .*?room for (\d+) hovels', roof) == ['0', '1'], 'unexpected grants on the two pulls')
check('site 1 HOVEL ROOFING' in roof and not occupants(roof), 'need a real unfinished roof')
check(re.search(r'^column 4825 4229: .*zone 3;', roof, re.M)
      and re.search(r"^column 4825 4228: .*zone 0, a path's; .*FOOTPATH", roof, re.M)
      and 'column 4825 4219: of stockpile zone 2' in roof, 'lost the lodge frontage')
print('The lodge alone grants no home. Two pulls give one house facing its path.')

# A broadleaf rooted at 4827,4227 reached across this lot. Its two high
# branches used to survive the axe above the builders' last row (86).
branches = [(4828, 4232, 89), (4829, 4230, 87), (4829, 4231, 88),
            (4834, 4232, 87), (4834, 4233, 88), (4834, 4234, 88),
            (4834, 4235, 89), (4835, 4233, 88), (4836, 4234, 89)]
expected = dict.fromkeys(branches, 'AIR')
expected.update({(4816, 4241, 83): 'LOG', (4834, 4232, 76): 'THATCH',
                 (4841, 4231, 73): 'LOG'})
samples = [arg for point in expected for arg in ('--block-at', *point)]
active = run('active', 24, 'roof', *samples)
for (x, y, z), material in expected.items():
    check(f'block {x} {y} {z}: {material}' in active.splitlines(),
          f'expected {material} at {x} {y} {z} after felling beside the lodge')
print('Both boughs cleared above the ridge. The frame, thatch and neighbouring trunk stand.')
check(occupants(active).get(15) == (2, 'WORKING_SPOUSE', 'HUNTER', 1), 'lost the hunter')
beds = family_home(active)
night = run('night', 18, 'roof')
check(family_home(night) == beds, 'family beds changed overnight')
sleepers = re.findall(r'^household: 2 member (\d+) .* home 1 bed TRUE .* SLEEPING ', night, re.M)
check(set(map(int, sleepers)) == beds.keys(), 'family did not sleep at the lodge')
run('morning', 6, 'night')
check(save('morning').read_bytes() == save('active').read_bytes(), 'occupied restart diverged')
closed = run('closed', 2, 'active', *close, '--later', .1, 'job', 15, 'Gatherer')
check('mixed storage at stockpile 2' in closed and 'Rose is now gatherer' in closed and family_home(closed) == beds,
      'withdrawal or a job change moved a resident')
print('Both parents and two children have separate beds. Reload and withdrawal kept the household together.')

# This house seed draws Mabel in an ordinary lottery. Keep the pile
# but withdraw permission before completion, then try an active lodge
# without hunters and an unrelated frontage with the hunter still waiting.
mixed = run('mixed', 12, 'roof', *close)
ordinary = occupants(mixed)
check('mixed storage at stockpile 2' in mixed and set(ordinary) == {11}, f'mixed draw {ordinary}')
fallback = run('fallback', 12, 'roof', '--later', 0, 'job', 15, 'Gatherer')
check('Rose is now gatherer' in fallback and occupants(fallback) == ordinary, 'no ordinary draw without hunters')

# A new hunter cannot displace Mabel. Only after her death is the
# dwelling vacant again, this time with a waiting hunter household.
vacant = run('vacant', 12, 'fallback', '--later', 0, 'job', 15, 'Hunter', '--later', 1, 'strike-down', 11, living=26)
before, event, _ = vacant.partition('struck down member 11')
check(event and 'Rose is now hunter' in before and occupants(before) == ordinary, 'eviction before vacancy')
check(family_home(vacant, waiting=13) == beds, 'lost the lodge preference on a new vacancy')
town = run('town', 94, 'open', '--later', 0, 'housing-pull', 1236, 1050, 1246, 1050, 1)
check('room for 1 hovels' in town and occupants(town) == ordinary, 'lodge priority crossed the village')
print('PASS mixed storage, no hunter and a separate street kept the ordinary draw. A vacancy let the family move in.')
PY
