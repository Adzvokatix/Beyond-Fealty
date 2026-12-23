#!/bin/bash
# Borrowing a draft team before a stable or stockyard. Compare each
# opening with hand carriage from the very same day-one save.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C
scratch=$(mktemp -d)
trap 'echo "Early haul runs kept in $scratch" >&2' ERR
python3 -u - "${BIN:-./bin}/colony_run" "$scratch" "${CASTLE_RUN_WORKERS:-2}" <<'PY'
from pathlib import Path
import math
import re
import subprocess
import sys

exe, scratch, workers = sys.argv[1:]
folder = Path(scratch)
# The last of the five logs at the second house comes in the evening
# on the two-pile opening. Follow both crews through that delivery.
far_seconds = 900
# The larger near house starts on its timber in the evening.
near_seconds = 900

def check(ok, reason):
    if not ok:
        raise SystemExit("FAIL " + reason)

def save(label):
    return folder / (label + '.castle')

def run(label, seconds, *orders, start=None, capture=False):
    args = [exe, '--seed', '1', '--workers', workers, '--days', f'{seconds / 1440:.9f}',
            '--site-map', '--early-stats', '--save', save(label)]
    if start:
        args.extend(['--load', save(start)])
    if capture:
        args.extend(['--save-early', folder / label])
    path = folder / (label + '.log')
    with path.open('w') as log:
        status = subprocess.run(args + list(map(str, orders)), stdout=log, stderr=subprocess.STDOUT)
    text = path.read_text()
    check(status.returncode == 0 and save(label).is_file() and 'state: ' in text,
          f'{label} did not finish\n{text[-600:]}')
    return text

def same(a, b):
    check(save(a).read_bytes() == save(b).read_bytes(), f'{a} differs from {b}')

def one(text, pattern):
    hits = re.findall(pattern, text, re.M)
    check(len(hits) == 1, f'expected one {pattern}, got {hits}')
    return hits[0]

def day_one(label, x, y, turn, road=False, store=False):
    orders = (['--later', 0.15, 'road', 1212, 1041, 1130, 1041,
               '--later', 0.2, 'stockpile-box', x, y, turn, '--later', 0.3, 'lumber-yard', x, y]
              if road else ['--stockpile-box', x, y, turn, '--lumber-yard', x, y])
    if store:
        orders = ['--stockpile-box', 1203, 1050, 2, *orders]
    text = run(label, 1440, '--time', 7, '--households', '--square', 1222, 1050, 0, *orders,
               '--later', 8, 'housing-pull', 1236, 1050, 1270, 1050, 2, '--yard-hours', '--caravan-stats')
    check('early team:' not in text and 'a lumber yard' in text, f'{label} day one')
    check(re.search(r'^rack: .* INSTALLED ', text, re.M), f'{label} missing rack')
    if road:
        check('road planned:' in text, f'{label} road missing')
    if store:
        check(text.count('stockpile put down:') == 2 and 'lumber yard designated: stockpile 3,' in text,
              f'{label} needs an ordinary stockpile and a separate lumber yard')
    return label

def road_day(label, x, y, turn):
    return day_one(label, x, y, turn, road=True)

def work(text, crew=27):
    line = re.findall(r'^colony: .*', text, re.M)[-1]
    check(f'27 in the band, {crew} living,' in line and ', 0 hungry,' in line, line)
    totals = one(text, r'^early work: trips (\d+) hand ticks (\d+) team ticks (\d+) workers (\d+\.\d+) seconds plans (\d+) cart searches (\d+)$')
    check(math.isclose((int(totals[1]) + int(totals[2])) / 20, float(totals[3]), abs_tol=0.001),
          'worker time must include every hand and the full assignment of the carter')
    return totals

def supplies(text):
    base = int(re.search(r'^colony: .*?tick (\d+);', text, re.M)[1])
    times = {1: [], 2: []}
    for tick, h, logs in re.findall(r'^site use: (\d+) house ([12]) \w+ logs (\d+)', text, re.M):
        arrival = times[int(h)]
        # These are one-second samples. Two carriers can reach a door
        # in that interval. The cart's individual lifts are checked below.
        added = int(logs) - len(arrival)
        check(0 <= added <= 2, f'house {h} inconsistent timber count')
        arrival.extend([(int(tick) - base) // 20] * added)
    # The near layout admits a larger first house. Its bill is 17 logs.
    for h, series in times.items():
        current, needed = one(text, rf'^house {h} \| Wood \| (\d+) of (\d+) logs$')
        check(len(series) == int(current) <= int(needed), f'house {h} timber and bill disagree')
    return times

def measure(text, label, cart=False, veto=False):
    times = supplies(text)
    trips, hand, tow, total, plans, routes = work(text)
    check(int(hand) > 0, f'{label} no hand carriage')
    if cart:
        check(trips == '1' and int(tow) > 0 and int(routes) > 0, f'{label} no team')
    elif veto:
        check(trips == tow == '0' and int(routes) > 0 and 'early team:' not in text,
              f'{label} expected a route check and no loan')
    else:
        check(trips == tow == routes == '0' and 'early team:' not in text, f'{label} needless hitch or probe')
    print(f'{label}, seconds for the logs {times}, labour {total} s (hand {int(hand)/20:g}, team {int(tow)/20:g}), plans {plans}, cart searches {routes}')
    return times

def rows(text):
    for line in text.splitlines():
        if line.startswith('early trip:'):
            parts = line.split()
            yield dict(zip(parts[2:26:2], parts[3:26:2])), tuple(parts[27:30]), tuple(parts[31:34])

# On each stop the leader lifts one log at a time. Look for each
# completed transfer, not a total that could hide a missing handoff.
def freight(text, site, n, loading=False):
    leg = '33' if loading else '36'
    expected = list(range(n + 1)) if loading else list(range(n, -1, -1))
    counts, hands = [], []
    for rec, _, _ in rows(text):
        if rec['leg'] == leg and rec['site'] == site:
            if rec['phase'] == '0':
                counts.append(int(rec['loaded']))
            if rec['held'] == '1':
                hands.append(int(rec['loaded']))
    check(counts == expected and set(hands) == set(range(n)), f'leg {leg} site {site} transfers {counts}, held {hands}')

def rails(text):
    return [one(text, rf'^early horse: {k} in 0 led 0 tied ([1-3])$') for k in range(1, 6)]

def parked(text, all_tied=True, team=None):
    cart, place = team or (bed, berth)
    one(text, rf'^early parked: tick \d+ cart {cart} at {re.escape(place)} load 0 towing FALSE by 0$')
    one(text, rf'^early tied: tick \d+ horse {cart} cart {cart}$')
    if all_tied:
        rails(text)

def frame(text, stage):
    return int(one(text, rf'^early frame: {stage} tick \d+ second (\d+)$'))

def resume(parent, text, seconds, *stages):
    for stage in stages:
        source = parent + '-' + stage
        elapsed = frame(text, stage)
        check(0 < elapsed < seconds, source)
        run('again-' + source, seconds - elapsed, start=source)
        same('again-' + source, parent)
    print(parent, 'restart bytes match at', ', '.join(stages))

# Leave the first pile for general supplies. A separate yard farther
# west makes this loan worthwhile, even counting the return journey.
far = day_one('far', 1188, 1050, 2, store=True)
foot = run('foot', far_seconds, '--no-early-hauls', start=far)
trip = run('trip', far_seconds, start=far, capture=True)
on_foot = measure(foot, 'far, hand')
by_cart = measure(trip, 'far, team', True)
for times in [on_foot, by_cart]:
    check(all(len(series) == 5 for series in times.values()), 'both crews must get five logs')
check(max(map(max, by_cart.values())) < max(map(max, on_foot.values())), 'no earlier finish for the two crews')
check(float(work(trip)[3]) < float(work(foot)[3]), 'the single loan should save worker time')

team = r'^early team: tick \d+ worker (\d+) horse (\d+) cart (\d+) pile (\d+) site (\d+) reserved (\d+) berth (.*)$'
worker, horse, bed, pile, site, logs, berth = one(trip, team)
check(horse == bed and horse in ['1','2','3'] and int(pile) > 0 and site in ['1','2'] and logs == '5', 'bad loan')
other = '1' if site == '2' else '2'
check(by_cart[int(site)][0] < on_foot[int(site)][0], 'no earlier first load')
check(by_cart[int(site)][-1] < on_foot[int(site)][-1], 'no earlier full load')
for rec, _, _ in rows(trip):
    check(rec['by'] == worker, 'handler changed')
    if rec['towing'] == 'TRUE':
        check(rec['horse'] == bed, 'wrong horse in shafts')
    if rec['leg'] in ['21','22','23','24','31','32','33','34']:
        check(sum(int(rec[k]) for k in ['reserved','held','loaded']) == 5, 'timber missing before delivery')
freight(trip, site, 5, loading=True)
freight(trip, site, 5)
parked(trip)
resume('trip', trip, far_seconds, 'HITCH', 'LOADING', 'OUTBOUND', 'DELIVER', 'HOME', 'UNHITCH')

# An empty-looking stand remains the team's. A change of occupation
# cannot abandon the log already in hand or free a second cart.
x, y, _ = berth.split()
refused = run('refused', far_seconds - frame(trip, 'OUTBOUND'), '--later', 0, 'stockpile-box',
              x, y, 0, start='trip-OUTBOUND')
one(refused, r'^later, .*stockpile refused: .*cart .*')
same('refused', 'trip')
trade = re.search(rf'^household: \d+ member {worker} \w+ \w+ (\w+)', trip, re.M)[1]
change = 'Forester' if trade == 'PORTER' else 'Porter'
job = run('job', far_seconds - frame(trip, 'LOADING'), '--later', 0, 'job', worker, change, start='trip-LOADING')
check('is now ' + change.lower() in job and one(job, team)[0] == worker, 'change of trade')
freight(job, site, 5)
parked(job)

# The stable site overlaps the kit cart's berth. With the other yard
# frontages the baggage cart can take the first loan. Order the stable
# while it is out and check the same loaded team arrives at the house.
def send_baggage(label, yard_x, seconds):
    base = day_one(label + '-base', yard_x, 1050, 2, store=True)
    sent = run(label + '-sent', seconds, start=base, capture=True)
    claims = re.findall(team, sent, re.M)
    check(claims, 'missing initial loan')
    _, draft, cart, _, first, count, place = claims[0]
    check(draft == cart == '3' and count == '5' and first in ['1', '2'], 'expected loaded baggage cart')
    freight(sent, first, 5, loading=True)
    freight(sent, first, 5)
    parked(sent, team=(cart, place))
    return sent, claims

def build_stable(label, source, loan, turn, seconds):
    handler, draft, cart, stock, first, _, place = loan
    replan = run(label, seconds, '--later', 0, 'stable-box', 1222, 1034.5, turn,
                 start=source + '-sent-OUTBOUND', capture=True)
    check('stable put down:' in replan, 'stable order missing')
    claims = re.findall(team, replan, re.M)
    check(claims and claims[0] == (handler, draft, cart, stock, first, '0', place), 'original loan changed')
    freight(replan, first, 5)
    return replan

def both_crews(text, relief=False):
    starts = list(re.finditer(team, text, re.M))
    check(int(work(text)[0]) == len(starts), 'team claims and trips disagree')
    check(len(starts) >= 3 if relief else len(starts) == 2, 'unexpected crew changes')
    _, draft, cart, stock, first, _, place = starts[0].groups()
    for claim in starts[1:-1]:
        check(claim.groups()[1:] == (draft, cart, '0', '0', '0', place), 'changed team or extra load during recovery')
    second = starts[-1]
    last = '1' if first == '2' else '2'
    check(second.groups()[1:] == (draft, cart, stock, last, '5', place), 'second crew did not reuse this team')
    first_leg, second_leg = text[:second.start()], text[second.start():]
    parked(first_leg, all_tied=False, team=(cart, place))
    freight(second_leg, last, 5, loading=True)
    freight(second_leg, last, 5)
    parked(second_leg, team=(cart, place))
    return first_leg

# With the stable opening north, both crews can use the team in turn.
_, claims = send_baggage('twice', 1190, 600)
check(len(claims) == 1, 'unexpected second loan before the stable order')
twice = build_stable('twice', 'twice', claims[0], 4, 600)
both_crews(twice)
resume('twice', twice, 600, 'HOME')
print('Stable ordered, both crews served in turn by cart', claims[0][2])

# The old stop left the lord's horse in a berry bush. Check a real
# dismount clear of that column and all five posts before any loan.
sent, claims = send_baggage('detour', 1189.5, far_seconds)
initial = (folder / 'detour-base.log').read_text()
landings = {(math.floor(4 * float(x)), math.floor(4 * float(y))) for x, y, down in re.findall(
    r'^mount: tick \d+ horse 5 cart 0 rider [1-9]\d* at ([\d.]+) ([\d.]+) [\d.]+ LORD down ([\d.]+) ',
    initial, re.M) if float(down) > 0}
check(len(landings) == 1 and (4819, 4193) not in landings, f'unsafe dismount {landings}')
posts = rails(initial)
check(posts[4] == '3' and rails(sent) == posts, 'uninterrupted loans changed the five tethers')
check(len(claims) == 2 and work(sent)[0] == '2', 'missing second loan')
_, draft, cart, stock, first, _, place = claims[0]
last = '1' if first == '2' else '2'
check(claims[1][1:6] == ('2', '2', stock, last, '5'), 'expected kit cart for the second crew')
freight(sent, last, 5, loading=True)
freight(sent, last, 5)
parked(sent, team=('2', claims[1][6]))

# Moving the kit cart for either stable leaves the spare at its rail.
# The original east-facing order now allows a direct, single loan.
direct = build_stable('direct', 'detour', claims[0], 2, 240)
check(work(direct)[0] == '1' and 'VIA_CAMP' not in direct, 'expected a single direct return')
parked(direct, team=(cart, place))
check(rails(direct) == posts[:4] + ['2'], 'direct return tethers')

# The west-facing stable blocks the direct turn. Follow the same
# empty team through the night, a stop at camp and a second loan.
detour = build_stable('detour', 'detour', claims[0], 6, 1440)
first_leg = both_crews(detour, relief=True)
waiting = re.findall(rf'^early waiting: tick \d+ cart {cart} logs 0 loose \d+ at (.*)$', first_leg, re.M)
check(len(waiting) >= 2 and len(set(waiting)) == 1, 'empty cart moved between handlers')
check(frame(first_leg, 'WAITING') < frame(first_leg, 'VIA_CAMP') < frame(first_leg, 'HOME'), 'return sequence')
check(any(r['leg'] == '36' and r['site'] == r['loaded'] == '0'
          for r, _, _ in rows(first_leg)), 'no empty stop on the way back')
check(rails(detour) == rails(direct), 'detour return tethers')
print('All five horses tied after both returns, camp stop on the way home from', waiting[0])
resume('detour', detour, 1440, 'WAITING', 'VIA_CAMP')

# Both the yard and recipient close while the first log is off the bed.
# Put it back before drawing all five to another store and unloading.
left = far_seconds - frame(trip, 'DELIVER')
cancel = run('cancel', left, '--later', 0, 'remove-stockpile', pile, '--raze', site, '.01666667',
             start='trip-DELIVER', capture=True)
check(f'stockpile {pile} is to go: its places closed' in cancel, 'yard closure')
check(f'raze: house {site} ' in cancel and 'marked for razing' in cancel, 'house cancellation')
freight(cancel, '0', 5)
parked(cancel)
resume('cancel', cancel, left, 'RETURN_LOAD')

# One log must now be loose at the fallen hand. The team stays still
# until the next worker reaches it on foot, then brings back the four.
# After the replacement returns the first cart, a fresh worker can
# take the emptied rack cart. Follow that complete second return too.
lost_seconds = left + 60
lost = run('lost', lost_seconds, '--later', 0, 'strike-down', worker, start='trip-DELIVER', capture=True)
work(lost, 26)
before = next(rows(lost))
check(before[0]['held'] == '1' and before[0]['loaded'] == '4', 'missing in-hand log')
loose = int(re.search(r'^colony: .*?logs stored, (\d+) lying', lost, re.M)[1])
where = one(lost, rf'^early waiting: tick \d+ cart {bed} logs 4 loose {loose + 1} at (.*)$')
check(where.split() == list(before[1]), 'cart moved when the hand died')
check('early cart | Waiting | for a handler' in lost and 'early cart | Handling | ' in lost,
      'cart sheet must show the wait and replacement handler')
hands = re.findall(team, lost, re.M)
check(len(hands) == 3 and hands[1][0] != worker and hands[1][1:3] == (horse, bed), 'wrong replacement team')
check(hands[2][1:6] == ('2', '2', pile, other, '5'), 'the freed rack cart did not supply the other site')
reused = list(re.finditer(team, lost, re.M))[2].start()
check('early parked:' in lost[:reused], 'second loan before parking')
for rec, cart, draft in rows(lost):
    if rec['leg'] == '54':
        check(cart == before[1] and draft == before[2] and rec['loaded'] == '4', 'unattended team moved')
# When stopped on a curve the horse and bed still follow the last
# few metres of the actual approach. Nothing jumps to a straight line.
move = next(row for row in rows(lost) if row[0]['leg'] == '34' and row[0]['site'] == '0')
for start, finish in zip(before[1:], move[1:]):
    check(math.dist(map(float, start), map(float, finish)) < 0.25, 'team shifted when the replacement took hold')
freight(lost[:reused], '0', 4)
parked(lost[:reused], all_tied=False)
next_trip = lost[reused:]
freight(next_trip, other, 5, loading=True)
freight(next_trip, other, 5)
parked(next_trip, team=('2', hands[2][6]))
resume('lost', lost, lost_seconds, 'WAITING', 'RECALL', 'LOADING')

# Same square, just the nearer lumber yard. There is enough distance
# to warrant checking the actual stop. Its last few metres on foot,
# repeated with each log, make the useful part of the tow too short.
short = day_one('short', 1203, 1050, 2)
run('short-foot', far_seconds, '--no-early-hauls', start=short)
skip = run('short-team', far_seconds, start=short)
skipped = measure(skip, 'short tow, long walks to the house', veto=True)
check(all(len(series) == 5 for series in skipped.values()), 'short haul left an incomplete timber bill')
same('short-foot', 'short-team')

# The two adjacent stacks close both grips at the middle of the
# baggage cart. The first log used to get stuck in its carrier's
# hands overnight. Keep a real lift from the offset stance on reload.
tight = day_one('tight', 1189, 1050, 2, store=True)
lift = run('side', 900, start=tight, capture=True)
_, draft, cart, yard, home, count, place = one(lift, team)
check(draft == cart == yard == '3' and count == '5', 'tight yard loan')
check(work(lift)[0] == '1' and all(len(s) == 5 for s in supplies(lift).values()), 'tight yard delivery')
freight(lift, home, 5, loading=True)
freight(lift, home, 5)
parked(lift, team=(cart, place))
seen = set()
for line in lift.splitlines():
    if not line.startswith('early trip:'):
        continue
    row = line.split()
    rec = dict(zip(row[2:26:2], row[3:26:2]))
    check(rec['leg'] != '53', 'stranded while lifting at the tight yard')
    if rec['leg'] == '33' and row[9] == '4' and rec['held'] == '1':
        x, y, _, _, hx, hy, _, _, px, py, _ = row[27:38]
        ax, ay = float(hx)-float(x), float(hy)-float(y)
        dx, dy = float(px)-float(x), float(py)-float(y)
        size = math.hypot(ax, ay)
        along = abs(ax*dx + ay*dy) / size
        across = abs(ax*dy - ay*dx) / size
        check(abs(along-0.34) < 0.02 and abs(across-1.02) < 0.02, 'missing side-board grip')
        seen.add(int(rec['loaded']))
check(seen == set(range(5)), 'each lift at the tight yard needs a reachable grip')
resume('side', lift, 900, 'LOADING')

near = day_one('near', 1243, 1036, 6)
run('near-foot', near_seconds, '--no-early-hauls', start=near)
local = run('near-auto', near_seconds, start=near)
near_times = measure(local, 'near')
check(all(near_times.values()) and len(near_times[2]) == 5, 'missing nearby deliveries')
same('near-foot', 'near-auto')

# The far yard is in service, but this opening already has enough
# timber at camp for both crews. Wait for both complete bills.
camp = road_day('camp', 1140, 1035.5, 4)
run('camp-foot', 1800, '--no-early-hauls', start=camp)
nearby = run('camp-auto', 1800, '--yard-hours', start=camp)
yard = int(one(nearby, r'^yard as loaded: zone \d+, a lumber yard; .*?, (\d+) logs on them;'))
stored = int(re.search(r'^colony: .*? (\d+) logs stored,', nearby, re.M)[1])
check(yard >= 10 and stored - yard >= 10, 'both yard and camp need enough timber')
camp_times = measure(nearby, 'near camp with a distant yard')
check(all(len(series) == 5 for series in camp_times.values()), 'camp timber not delivered')
same('camp-foot', 'camp-auto')

# Follow the same kit cart through two successive loans. A useful
# route can save labour even after both full journeys back to camp.
road = road_day('farther', 1190, 1046.5, 0)
walked = run('road-foot', 1800, '--no-early-hauls', start=road)
drawn = run('road-team', 1800, start=road)
hand_times, team_times = supplies(walked), supplies(drawn)
hand_work, team_work = work(walked), work(drawn)
check(hand_work[0] == hand_work[5] == '0' and team_work[0] == '2', 'two loans expected on the road')
loans = list(re.finditer(team, drawn, re.M))
check(len(loans) == 2 and loans[0][7] == loans[1][7], 'the team needs its original berth between loans')
for j, loan in enumerate(loans):
    _, draft, cart, _, home, loads, place = loan.groups()
    check(draft == cart == '2' and loads == '5', 'each loan should use the original kit cart')
    leg = drawn[loan.start():loans[1].start() if j == 0 else len(drawn)]
    freight(leg, home, 5, loading=True)
    freight(leg, home, 5)
    parked(leg, all_tied=(j == 1), team=(cart, place))
for h in hand_times:
    check(len(hand_times[h]) == len(team_times[h]) == 5
          and team_times[h][-1] < hand_times[h][-1], f'no earlier complete supply at house {h}')
check(float(team_work[3]) < float(hand_work[3]), 'the road trip should save worker time')
print(f'Road by hand {hand_times}, {hand_work[3]} worker seconds. Two kit cart loans {team_times}, {team_work[3]} worker seconds.')

print('PASS camp team delivers earlier, returns, survives interruptions and leaves near trips on foot')
PY
