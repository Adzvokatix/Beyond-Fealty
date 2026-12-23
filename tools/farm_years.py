"""Follow a retinue through three thaws. Run separately from short delivery checks."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile


START = ("--households --winter-store 10 --square 1222 1050 0 "
         "--later 0.1 stockpile-box 1210 1050 0 --later 0.2 farmstead 1210 1050 "
         "--later 5 stockpile-box 1234 1063 1 --later 5.1 farmstead 1234 1063").split()
LONG_SITE = ("--households --winter-store 10 --square 840 840 1 "
             "--later 0.1 stockpile-box 831.4 831.4 3 --later 0.2 farmstead 831.4 831.4 "
             "--later 10.96 long-strips 831.4 831.4 --later 11 expand-farm 831.4 831.4 "
             "--later 11.1 expand-farm 831.4 831.4").split()
# Add the second farm after the spring planting window in year two.
# Its first crops are winter grain and the following spring's roots.
RIVERSIDE = ("--later 480 stockpile-box 938 896 0 --later 480.1 farmstead 938 896 "
             "--later 500 long-strips 938 896 --later 500.1 expand-farm 938 896 "
             "--later 500.2 expand-farm 938 896").split()
NEXT = {"GROWING_CORN": "GROWING_ROOTS", "GROWING_ROOTS": "REST_GRASS", "REST_GRASS": "GROWING_CORN"}


def food_balance(text, name, corn, roots, prior):
    # This fixture has no orchard or livestock. Fruit comes from wild trees,
    # meat from deer. After stores mix, a meal cannot be assigned to a field.
    goods = ("BERRIES", "APPLES", "VEGETABLES", "GRAIN", "MEAT",
             "RATION_BREAD", "SEED_GRAIN", "VEGETABLE_SEED")
    account = {}
    for stage, kind, values in re.findall(r"^farm balance: (start|end) (\w+) (.*)$", text, re.M):
        account[stage, kind] = {k: int(v) for k, v in re.findall(r"(\w+) (\d+)", values)}
    summary = {}
    for stage, values in re.findall(r"^farm sources: (start|end) (.*)$", text, re.M):
        summary[stage] = {k: int(v) for k, v in re.findall(r"([a-z]+(?: [a-z]+)?) (\d+)", values)}
    if set(summary) != {"start", "end"} or set(account) != {(s, k) for s in summary for k in goods}:
        raise ValueError(f"{name} incomplete farm accounts")

    def change(field):
        return summary["end"][field] - summary["start"][field]

    def row(kind, field):
        return account["end", kind][field]

    grain_bays, root_bays = change("grain sections"), change("root sections")
    entering = {"SEED_GRAIN": prior[0], "VEGETABLE_SEED": prior[1]}
    standing = {"SEED_GRAIN": corn, "VEGETABLE_SEED": roots}
    harvested = {"SEED_GRAIN": grain_bays, "VEGETABLE_SEED": root_bays}
    produced = {kind: row(kind, "gained") for kind in goods}
    produced["SEED_GRAIN"] = grain_bays
    produced["VEGETABLE_SEED"] = 2 * root_bays
    produced["GRAIN"] += change("gleaned")
    for kind in goods:
        if kind in entering and entering[kind] + row(kind, "sown") != standing[kind] + harvested[kind]:
            raise ValueError(f"{name} {kind} sowing and reaping do not balance")
        opening = account["start", kind]
        pot = row(kind, "pot") - opening["pot"]
        raw = row(kind, "raw") - opening["raw"]
        lost = change("meat lost") if kind == "MEAT" else 0
        missing = opening["left"] + produced[kind] - pot - raw - lost - row(kind, "sown") - row(kind, "left")
        if missing:
            raise ValueError(f"{name} {kind} unexplained change {-missing:+d}")
        print(f"  {kind} opening {opening['left']} gained {produced[kind]} sown {row(kind, 'sown')} "
              f"pot {pot} raw {raw} lost {lost} left {row(kind, 'left')}")

    if grain_bays and row("GRAIN", "pot") <= account["start", "GRAIN"]["pot"]:
        raise ValueError(f"{name} the cook ignored the entire grain harvest")
    farm_grain = row("GRAIN", "gained")
    farm_roots = produced["VEGETABLES"] - change("pulled")
    if not (18 * grain_bays <= farm_grain <= 30 * grain_bays and 4 * root_bays <= farm_roots <= 6 * root_bays):
        raise ValueError(f"{name} unexpected yield of {farm_grain} handfuls and {farm_roots} roots")
    farm = farm_grain * row("GRAIN", "points") + farm_roots * row("VEGETABLES", "points")
    plants = sum(produced[k] * row(k, "points") for k in ("GRAIN", "VEGETABLES", "BERRIES", "APPLES"))
    if not plants:
        raise ValueError(f"{name} no plant food gathered")
    print(f"  {grain_bays} sections gave {farm_grain} grain, {root_bays} gave {farm_roots} vegetables. "
          f"Wild vegetables {change('pulled')}, wild grain {change('gleaned')}. "
          f"Wild share of new plant food by pot value {(plants-farm)/plants:.1%} "
          f"(fields {farm}, wild {plants-farm} points). Cooked {change('cooked')}, eaten {change('eaten')} points.",
          flush=True)
    return farm_grain, farm_roots, farm, plants - farm


def check_year(path, prior, seed, prior_grain, long_site=False, *, year, riverside=False):
    text = path.read_text()
    food = re.findall(r"^food: day (\d+ \d+\.\d) h: +(\d+) living,.*?days ([\d.]+) \(held ([\d.]+)\)", text, re.M)
    if not food or any(living != "27" for _, living, _, _ in food):
        raise ValueError(f"{path.name} lost a household member or a food report")
    residents = re.findall(r"^farm households: (start|end) workers (\d+) young (\d+) grown (\d+)$", text, re.M)
    opening = ("18", "7", "0")
    grown = ("25", "0", "7")
    # The second run spans the first anniversary. The third loads it.
    start = grown if year >= 3 else opening
    end = grown if year >= 2 else opening
    if residents != [("start", *start), ("end", *end)]:
        raise ValueError(f"{path.name} unexpected change in working households {residents}")
    days = {hour: (float(stock), float(held)) for hour, _, stock, held in food}
    if days["44 12.0"][1] < 1 or days["45 0.0"][1] != 0 or days["59 12.0"][0] < 1:
        raise ValueError(f"{path.name} did not build, release and live on the winter reserve")

    def stored(kind):
        return sum(map(int, re.findall(rf"^pile \d+ \w+ {kind} (\d+) ", text, re.M)))

    survey = re.findall(r"^field: (\d+) strip (\d+) .*? bays (\d+) (\w+) (\w+)$", text, re.M)
    fields = {(farm, n): (int(bays), work) for farm, n, bays, _, work in survey}
    if long_site:
        farms = {"2", "3"} if riverside else {"2"}
        strips = {(farm, str(i)) for farm in farms for i in range(1, 10)}
        if set(fields) != strips or any(max(fields[farm, str(i)][0] for i in range(1, 10)) != 9
                                        for farm in farms):
            raise ValueError(f"{path.name} lost long strips {fields}")
        if riverside:
            water = [wet for z, _, _, wet, _ in survey if z == "3"]
            if not any(wet in ("water", "mixed") for wet in water):
                raise ValueError(f"{path.name} no riverside strip in reach of water")
            print(f"  Riverside farm has {water.count('water')} watered, {water.count('mixed')} mixed "
                  f"and {water.count('rain')} rainfed strips")
        for key, (length, work) in fields.items():
            if key in prior:
                size, previous = prior[key]
                if length < size or (length > size and previous != "REST_GRASS"):
                    raise ValueError(f"{path.name} changed a working strip {key}")
                expected = NEXT[previous]
            else:
                farm, n = key
                expected = ("REST_GRASS", "GROWING_CORN", "GROWING_ROOTS")[(int(n) - 1) % 3]
                if farm == "3":
                    expected = NEXT[expected]
            if work != expected:
                raise ValueError(f"{path.name} wrong rotation on {key}")
    else:
        # The straight farm has room for two strips. The diagonal has all three.
        diagonal = {work for (farm, _), (_, work) in fields.items() if farm == "3"}
        if not any(farm == "2" for farm, _ in fields) or diagonal != set(NEXT):
            raise ValueError(f"{path.name} lost a farm or a course {fields}")
        if prior and fields != {key: (size, NEXT[work]) for key, (size, work) in prior.items()}:
            raise ValueError(f"{path.name} did not advance each strip one course {fields}")
    planted = {(farm, n): (int(count), crop) for farm, n, count, crop in re.findall(
        r"^seedbed: (\d+) strip (\d+) .*? sown (\d+) of \d+ (\w+)$", text, re.M)}
    expected = {key: (size, work.removeprefix("GROWING_")) for key, (size, work) in fields.items()
                if work != "REST_GRASS"}
    if planted != expected:
        raise ValueError(f"{path.name} incomplete sowing {planted}")

    # Reaping restores one grain measure per sown section. Roots return
    # two seed portions for one spent. Established strips rest after roots.
    if long_site and not prior:
        # The first summer can run out of time or seed before all sections
        # are planted. Count the actual harvest. Later springs sow in full.
        harvest = int(re.search(r"^farm sources: end .* root sections (\d+)", text, re.M)[1])
        if not 12 < harvest <= seed:
            raise ValueError(f"{path.name} unexpected first harvest of {harvest} sections")
        seed += harvest
    else:
        # A newly opened riverside strip can rest without a preceding harvest.
        seed += sum(size for key, (size, work) in fields.items()
                    if work == "REST_GRASS" and (not prior or key in prior))
    corn = sum(size for size, crop in planted.values() if crop == "CORN")
    roots = sum(size for size, crop in planted.values() if crop == "ROOTS")
    if stored("SEED_GRAIN") + corn != 60 or stored("VEGETABLE_SEED") + roots != seed:
        raise ValueError(f"{path.name} seed in storage and the ground does not balance")
    cooked = re.findall(r"^camp: .*?cooked from .*?, (\d+) grain", text, re.M)
    grain = stored("GRAIN") + (int(cooked[-1]) if cooked else 0)
    # Count each handful at the farm or in the cook's cumulative tally.
    # Even a dry harvest of the previous spring's crop gives 18 per bay.
    # Other hands can also bring wild grain in with straw.
    reaped = sum(size for size, work in prior.values() if work == "GROWING_CORN")
    if grain - prior_grain < 18 * reaped:
        raise ValueError(f"{path.name} only {grain-prior_grain} new handfuls from {reaped} grain sections")
    if not stored("HAY"):
        raise ValueError(f"{path.name} missing hay")
    print(f"{path.stem}  winter {days['45 0.0'][0]} days, last night {days['59 12.0'][0]} days, "
          f"hay {stored('HAY')}, food grain {stored('GRAIN')} (+{grain-prior_grain} gathered or reaped), "
          f"seed grain {60-corn} + {corn} sown, "
          f"vegetable seed {seed-roots} + {roots} sown", flush=True)
    prior_roots = sum(size for size, work in prior.values() if work == "GROWING_ROOTS")
    balance = food_balance(text, path.stem, corn, roots, (reaped, prior_roots))
    return (fields, seed, grain), balance


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--long-strips", action="store_true", help="try nine strips on the open farm")
    parser.add_argument("--compare-farms", action="store_true",
                        help="compare the open farm with a second nine-strip farm by the river from year two")
    options = parser.parse_args()
    long_site = options.long_strips or options.compare_farms
    run = Path(os.environ.get("BIN", "bin")).resolve() / "colony_run"
    workers = os.environ.get("CASTLE_RUN_WORKERS", "2")
    directory = Path(tempfile.mkdtemp(prefix="farm_years_"))
    print(f"Logs and saves in {directory}", flush=True)

    # Arrive on day 19 at 07:00. Stop each year just before day three
    # of spring, after sowing but before the first new roots can ripen.
    def run_year(year, name, args, state, riverside=False):
        days = "43.7" if year == 1 else "60"
        log, save = directory / f"{name}.log", directory / f"{name}.castle"
        with log.open("w") as stream:
            subprocess.run([run, "--seed", "1", "--workers", workers, "--time", "7", "--days", days,
                            "--log-hours", "12", "--pile-map", "--farm-totals", "--save", save, *args],
                           check=True, stdout=stream, stderr=subprocess.STDOUT)
        state, balance = check_year(log, *state, long_site, year=year, riverside=riverside)
        return save, state, balance

    first, opening, _ = run_year(1, "first", LONG_SITE if long_site else START, ({}, 20, 0))
    second, state, _ = run_year(2, "second", ["--load", first], opening)
    _, _, single = run_year(3, "third", ["--load", second], state)
    if options.compare_farms:
        # Branch from the same save. The first full harvest on both farms
        # comes in year three, after winter sowing at the new stockpile.
        second, state, _ = run_year(2, "river-second", ["--load", first, *RIVERSIDE], opening, riverside=True)
        _, _, both = run_year(3, "river-third", ["--load", second], state, riverside=True)
        print("Third year, one farm vs two by pot value")
        for label, (grain, roots, farm, wild) in (("One farm", single), ("Two farms", both)):
            print(f"  {label}  {grain} grain, {roots} vegetables from fields. "
                  f"New plant food from fields {farm}, wild {wild} points ({wild/(farm+wild):.1%} wild)")


if __name__ == "__main__":
    main()
