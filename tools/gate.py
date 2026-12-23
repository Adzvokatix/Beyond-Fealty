"""Run selected Castle checks or the full clean-commit gate."""
import argparse
import fcntl
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
import filecmp
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
DATA = "docs/design/castle_game_data.json"
CPUS = len(os.sched_getaffinity(0))
# Scenarios already start several colony_run processes internally.
DEFAULT_JOBS = 2 if CPUS >= 8 else 1
CHECKS = """water_sim_check edit_check ui_check dynamics_check serf_check
path_check colony_check deer_check habitat_check wildlife_check bird_check snow_check hunting_ground_check fishing_bank_check lake_shore_check fisher_hut_check hut_fitting_check fishing_ground_check fishing_tackle_check fish_stock_check angling_check pick_check home_check bay_check camera_check wear_check""".split()
BOTH = """stockyard_sites turned_streets square_sites turned_stable build_drawn
path_verge stable_verge zone_edges paths_beside road corner_store pile_ring lumber_yard
local_first households door_drop pile_walls pile_flat feet_down stair_landing site_steps cart_hauls
deliveries rely rely_out rely_stable rely_hand yard_replace stable_replace design_tables""".split()
RELEASE = "herd_places wildlife_hunt hunting_trip lodge_homes lake_hut lake_build lake_joinery fishing_marks fish_stew fishing_trip fishing_ice fishing_stores fish_cart path_sites level_sites path_pull camp_terrace kit_delivery kit_workshop cart_approaches cart_clearance timber_clearance deer_clearance fresh_meat farmstead stable_growth stable_entry raze_vacant store_floor pallet_work rack_delivery early_hauls farm_growth fallow_dressing granary apiary house_fires tent_loans".split()
GROUPS = {
    "smoke": "dynamics_check ui_check pick_check",
    "people": "serf_check deer_check",
    "waterside": "fishing_bank_check fishing_ground_check fishing_tackle_check fish_stock_check angling_check fishing_marks fish_stew fishing_trip fishing_ice fishing_stores fish_cart",
    "lakeside": "lake_shore_check fisher_hut_check hut_fitting_check fishing_bank_check fishing_ground_check lake_hut lake_build lake_joinery",
    "hunting": "hunting_ground_check wildlife_check wildlife_hunt hunting_trip lodge_homes",
    "wildlife": "habitat_check wildlife_check wildlife_release wildlife_hunt bird_check",
    "paths": "path_check turned_streets paths_beside road",
    "building": "home_check bay_check camp_terrace build_drawn stair_landing site_steps stable_growth raze_vacant store_floor pallet_work",
    "storage": "corner_store lumber_yard local_first fresh_meat farmstead granary",
    "hauling": "cart_hauls stable_entry cart_approaches cart_clearance timber_clearance deer_clearance rack_delivery early_hauls deliveries rely_hand",
    "terrain": "water_sim_check edit_check level_sites zone_edges",
    "replay": "reference_check today_check today_before",
    "design": "data design_tables",
}


@dataclass(frozen=True)
class Task:
    command: tuple
    mains: tuple  # (mode, main) pairs needed by this check


def task_list():
    tasks = {"stress": Task(("tools/stress.sh", "runner"), (("release", "colony_run"),))}
    for name in CHECKS:
        tasks[name] = Task((f"./bin/debug/{name}",), (("debug", name),))
    # A damaged save must be refused even with compiler checks off.
    tasks["wildlife_release"] = Task(("./bin/wildlife_check",), (("release", "wildlife_check"),))
    tasks["wear_release"] = Task(("./bin/wear_check",), (("release", "wear_check"),))
    for name in BOTH + RELEASE + ["reference_check", "today_check", "today_before"]:
        script = "today_check" if name == "today_before" else name
        command = (f"tools/{script}.sh",) + (("--before",) if name == "today_before" else ())
        main = "design_dump" if name == "design_tables" else "colony_run"
        tasks[name] = Task(command, (("release", main),))
        if name in BOTH:
            tasks[name + ".debug"] = Task(command, (("debug", main),))
    tasks["flora"] = Task((), (("release", "flora_stats"), ("debug", "flora_stats")))
    tasks["trestle_tables"] = Task(("tools/kit_workshop.sh", "--tables-only"), (("release", "colony_run"),))
    tasks["workshop_supply"] = Task(("tools/kit_workshop.sh", "--supply-only"), (("release", "colony_run"),))
    tasks["timber_demand"] = Task(("tools/kit_workshop.sh", "--timber-only"), (("release", "colony_run"),))
    tasks["furniture_store"] = Task(("tools/kit_workshop.sh", "--furniture-only"), (("release", "colony_run"),))
    tasks["bedside_shelves"] = Task(("tools/kit_workshop.sh", "--shelves-only"), (("release", "colony_run"),))
    tasks["gate_checks"] = Task((sys.executable, "tools/test_gate.py"), ())
    tasks["data"] = Task((sys.executable, "tools/mechanics_check.py", "--data-only", "--doc", DATA), ())
    return tasks


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args])


def snapshot(destination, revision):
    if revision:
        subprocess.run(["bash", "-o", "pipefail", "-c",
                        'git archive "$1" | tar -x -C "$2"', "gate", revision, destination],
                       cwd=ROOT, check=True)
    else:
        files = git("ls-files", "--cached", "--others", "--exclude-standard", "-z")
        subprocess.run(["rsync", "-a", "--ignore-missing-args", "--from0", "--files-from=-",
                        str(ROOT) + "/", destination], input=files, check=True)


def execute(command, directory, log, env=None):
    with log.open("w") as output:
        try:
            return subprocess.run(command, cwd=directory, env=env, stdout=output,
                                  stderr=subprocess.STDOUT).returncode
        except OSError as error:
            print(error, file=output)
            return 1


def build_command(mode):
    return ["gprbuild", "-P", "castle.gpr", f"-XCASTLE_MODE={mode}"]


def clean_build(output):
    return not any("error:" in line or ("warning:" in line and "water_sim_check" not in line)
                   for line in output.decode(errors="replace").splitlines())


def build(directory, mode, mains, workers):
    log = directory / f"build_{mode}.log"
    command = [*build_command(mode), f"-j{workers}", *(name + ".adb" for name in sorted(mains))]
    status = execute(command, directory, log)
    return status == 0 and clean_build(log.read_bytes())


def toolchain():
    # The archived castle.gpr supplies the compiler flags. Include the
    # selected tools and their search paths, independent of the job count.
    keys = ("PATH", "COMPILER_PATH", "LIBRARY_PATH", "LD_LIBRARY_PATH", "GCC_EXEC_PREFIX")
    env = sorted((k, v) for k, v in os.environ.items()
                 if k in keys or k.startswith(("ADA_", "GNAT", "GPR")))
    stamp = hashlib.sha256(repr(env).encode())
    try:
        for name in ("gprbuild", "gcc", "gnatbind", "gnatls", "ld"):
            binary = shutil.which(name)
            if not binary:
                return None
            stamp.update(os.fsencode(binary))
            stamp.update(Path(binary).read_bytes())
    except OSError:
        return None
    return stamp.hexdigest()


def build_receipt(log, revision, mode, compiler):
    """Only an explicit success line in gate.log can vouch for this output."""
    try:
        if not compiler or not log.is_file() or log.is_symlink():
            return None
        output = log.read_bytes()
    except OSError:
        return None
    if not output.strip() or not clean_build(output):
        return None
    stamp = hashlib.sha256(repr((revision, build_command(mode), compiler)).encode())
    stamp.update(output)
    return f"FULL_BUILD {mode} {stamp.hexdigest()}"


def check_log(name):
    return f"check_{name}.log" if name in CHECKS else f"{name}.log"


def prior_passes(source, directory, revision, selected):
    """Recover finished checks only. Never execute the previous snapshot."""
    lines = (source / "gate.log").read_text().splitlines(keepends=True)
    header = f"full gate on {revision}; {len(selected)} checks; "
    if not lines or not lines[0].startswith(header) or "gate done: passed\n" in lines:
        raise ValueError("resume requires an unfinished full gate for the same commit and check count")
    # Compare the previous sources to the freshly extracted Git archive,
    # before either build creates any output in the new directory.
    for path in directory.rglob("*"):
        if path.is_file():
            relative = path.relative_to(directory)
            old = source / relative
            if not old.is_file() or old.is_symlink() or not filecmp.cmp(old, path, shallow=False):
                raise ValueError(f"previous gate source changed: {relative}")
    passed = {}
    for line in lines[1:]:
        fields = line.split()
        if len(fields) < 2 or fields[1] not in selected:
            continue
        status, name = fields[:2]
        if status in {"FAIL", "SKIP"}:
            passed.pop(name, None)
        elif (status == "PASS" and len(fields) == 4 and line.endswith("\n")
              and fields[3] == check_log(name)):
            log = source / check_log(name)
            if log.is_file() and not log.is_symlink() and log.stat().st_size:
                passed[name] = line.rstrip()
    return passed, lines


def run_check(name, task, directory):
    start = time.monotonic()
    log = directory / check_log(name)
    scratch = directory / "tmp" / name
    scratch.mkdir(parents=True)
    env = dict(os.environ, TMPDIR=str(scratch))
    for key in ("EXTRA", "KEEP", "OUT"):
        env.pop(key, None)
    mode = task.mains[0][0] if task.mains else "release"
    env["BIN"] = "./bin/debug" if mode == "debug" else "./bin"
    if any(main == "colony_run" for _, main in task.mains):
        # Several scenarios start many simulations at once. Do not give
        # every map the whole machine. Stress compares against 2 and 3.
        workers = 1 if CPUS < 16 else (4 if name == "stress" else 2)
        env["CASTLE_RUN_WORKERS"] = str(workers)
    if name == "flora":
        hashes = []
        for mode, binary, filename in (("release", "bin/flora_stats", "flora_r.log"),
                                       ("debug", "bin/debug/flora_stats", "flora_d.log")):
            part = directory / filename
            status = execute([binary], directory, part, env)
            lines = part.read_text(errors="replace").splitlines()
            value = next((line.split()[-1] for line in lines if "hash" in line.lower()), "")
            hashes.append(value if status == 0 else "")
        ok = bool(hashes[0]) and hashes[0] == hashes[1]
        log.write_text(f"release {hashes[0]}\ndebug {hashes[1]}\n")
    else:
        ok = execute(task.command, directory, log, env) == 0
    if ok:
        shutil.rmtree(scratch)
    return ok, time.monotonic() - start, log.name


def recent_full(revision, history):
    # A pass on a sibling branch or on a working tree cannot cover this history.
    for commit in git("rev-list", "--first-parent", "--max-count=5", revision).decode().splitlines():
        stamp = history / commit
        if stamp.exists():
            if stamp.read_text().strip() != "passed":
                return None
            if commit == revision or time.time() - stamp.stat().st_mtime < 7 * 86400:
                return commit
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("commit", nargs="?", help="revision to archive (full gates default to HEAD)")
    parser.add_argument("directory", nargs="?", type=Path, help="empty directory for the snapshot and logs")
    parser.add_argument("--out", type=Path, help="same as the directory argument")
    parser.add_argument("--only", action="append", default=[], metavar="NAME[,NAME...]",
                        help="check names or groups; defaults to the working tree")
    parser.add_argument("--worktree", action="store_true", help="snapshot tracked and nonignored working files")
    parser.add_argument("--jobs", type=int, default=DEFAULT_JOBS, help="maximum concurrent check programs")
    parser.add_argument("--list", action="store_true", help="show groups and selected checks without running")
    parser.add_argument("--periodic", action="store_true", help="run a full commit gate when due")
    parser.add_argument("--resume-from", type=Path, metavar="DIR",
                        help="reuse verified passes from an interrupted full gate on this commit")
    args = parser.parse_args()
    if args.jobs < 1 or (args.directory and args.out) or (args.worktree and args.commit):
        parser.error("use positive --jobs, one destination, and one source")
    if args.periodic and (args.only or args.worktree):
        parser.error("--periodic requires a full committed snapshot")
    if args.resume_from and (args.only or args.worktree or args.list or args.periodic):
        parser.error("--resume-from requires a full committed gate without --periodic or --list")
    tasks = task_list()
    full = not args.only
    if not full:
        tasks["site_walls"] = Task(("./bin/debug/colony_check", "--site-walls-only"), (("debug", "colony_check"),))
        tasks["yard_rim"] = Task(("./bin/debug/colony_check", "--yard-rim-only"), (("debug", "colony_check"),))
        tasks["load_grip"] = Task(("./bin/debug/serf_check", "--load-grip-only"), (("debug", "serf_check"),))
        tasks["hearth_work"] = Task(("./bin/debug/colony_check", "--hearth-only"), (("debug", "colony_check"),))
        tasks["hearth_hands"] = Task(("./bin/debug/serf_check", "--hearth-only"), (("debug", "serf_check"),))
        tasks["riding"] = Task(("./bin/debug/serf_check", "--riding-only"), (("debug", "serf_check"),))
        tasks["building_tools"] = Task(("./bin/debug/serf_check", "--building-tools-only"), (("debug", "serf_check"),))
        tasks["building_work"] = Task(("tools/lumber_yard.sh", "--building-only"), (("release", "colony_run"),))
        tasks["work_shed"] = Task(("tools/kit_workshop.sh", "--shed-only"), (("release", "colony_run"),))
        tasks["workroom"] = Task(("tools/kit_workshop.sh", "--room-only"), (("release", "colony_run"),))
        for layout in ("compact", "scattered"):
            tasks["winter_" + layout] = Task(("tools/winter_homes.sh", layout), (("release", "colony_run"),))
            tasks["fishing_" + layout] = Task(("tools/winter_homes.sh", layout, "fishing"), (("release", "colony_run"),))
        tasks["lake_winter"] = Task(("tools/lake_winter.sh",), (("release", "colony_run"),))
        tasks["task_tools"] = Task(("tools/task_tools.sh",), (("release", "colony_run"),))
        tasks["clearing"] = Task(("./bin/debug/colony_check", "--clearing-only"), (("debug", "colony_check"),))
        tasks["square_walks"] = Task(("./bin/debug/colony_check", "--square-walks-only"), (("debug", "colony_check"),))
        tasks["wall_joins"] = Task(("tools/zone_edges.sh", "--joins-only"), (("release", "colony_run"),))
        tasks["yard_stairs"] = Task(("tools/stockyard_sites.sh", "--stairs-only"), (("release", "colony_run"),))
        tasks["pastures"] = Task(("./bin/debug/colony_check", "--pastures-only"), (("debug", "colony_check"),))
        tasks["pen_banks"] = Task(("./bin/debug/colony_check", "--pen-banks-only"), (("debug", "colony_check"),))
        tasks["earthwork"] = Task(("./bin/debug/colony_check", "--earth-only"), (("debug", "colony_check"),))
        tasks["orchard_sites"] = Task(("tools/orchard_sites.sh",), (("release", "colony_run"),))
        tasks["building_crew"] = Task(("./bin/debug/colony_check", "--crew-only"), (("debug", "colony_check"),))
        tasks["housing_surveys"] = Task(("./bin/debug/colony_check", "--housing-surveys-only"), (("debug", "colony_check"),))
        tasks["raze_work"] = Task(("./bin/debug/colony_check", "--raze-only"), (("debug", "colony_check"),))
        tasks["orchard"] = Task(("./bin/debug/colony_check", "--orchard-only"), (("debug", "colony_check"),))
        tasks["granary_orders"] = Task(("./bin/debug/colony_check", "--granary-only"), (("debug", "colony_check"),))
        tasks["growing"] = Task(("./bin/debug/colony_check", "--growing-only"), (("debug", "colony_check"),))
        tasks["counsel"] = Task(("./bin/debug/colony_check", "--counsel-only"), (("debug", "colony_check"),))
        tasks["winter_hunt"] = Task(("./bin/debug/colony_check", "--winter-hunt-only"), (("debug", "colony_check"),))
        tasks["farm_orders"] = Task(("./bin/debug/colony_check", "--farm-only"), (("debug", "colony_check"),))
        tasks["farm_years"] = Task((sys.executable, "tools/farm_years.py"), (("release", "colony_run"),))
        tasks["long_fields"] = Task((sys.executable, "tools/farm_years.py", "--long-strips"),
                                    (("release", "colony_run"),))
        tasks["job_kit"] = Task(("./bin/debug/colony_check", "--kit-only"), (("debug", "colony_check"),))
        tasks["cook_hands"] = Task(("./bin/debug/serf_check", "--hands-only"), (("debug", "serf_check"),))
    selected = {}
    for selection in args.only:
        for name in selection.split(","):
            for key in GROUPS.get(name, name).split(" "):
                if key not in tasks:
                    parser.error(f"unknown check or group {key!r}; see --list")
                selected[key] = tasks[key]
    if full:
        selected = tasks.copy()
    worktree = args.worktree or (not args.commit and (not full or args.list))
    revision = None if worktree else git("rev-parse", "--verify", "--end-of-options",
                                         (args.commit or "HEAD") + "^{commit}").decode().strip()
    # The original gate shipped before the standalone data and gate-runner checks.
    if full and revision and subprocess.run(
            ["git", "-C", ROOT, "cat-file", "-e", f"{revision}:tools/gate.py"],
            stderr=subprocess.DEVNULL).returncode:
        selected.pop("gate_checks", None)
        selected.pop("data", None)
    if full and revision:
        for name, source in (("bay_check", "bay_check.adb"), ("home_check", "home_check.adb"),
                             ("wear_check", "wear_check.adb"), ("wear_release", "wear_check.adb"),
                             ("camp_terrace", "camp_terrace.sh"), ("stable_growth", "stable_growth.sh"),
                             ("stable_entry", "stable_entry.sh"), ("raze_vacant", "raze_vacant.sh"),
                             ("store_floor", "store_floor.sh"),
                             ("pallet_work", "pallet_work.sh"), ("fallow_dressing", "fallow_dressing.sh"),
                             ("granary", "granary.sh"), ("rack_delivery", "rack_delivery.sh"),
                             ("habitat_check", "habitat_check.adb"), ("wildlife_check", "wildlife_check.adb"),
                             ("bird_check", "bird_check.adb"), ("snow_check", "snow_check.adb"),
                             ("fishing_bank_check", "fishing_bank_check.adb"),
                             ("lake_shore_check", "lake_shore_check.adb"),
                             ("fisher_hut_check", "fisher_hut_check.adb"),
                             ("hut_fitting_check", "hut_fitting_check.adb"),
                             ("hunting_ground_check", "hunting_ground_check.adb"),
                             ("hunting_trip", "hunting_trip.sh"),
                             ("lodge_homes", "lodge_homes.sh"),
                             ("lake_hut", "lake_hut.sh"), ("lake_build", "lake_build.sh"),
                             ("lake_joinery", "lake_joinery.sh"),
                             ("fishing_ground_check", "fishing_ground_check.adb"),
                             ("fishing_tackle_check", "fishing_tackle_check.adb"),
                             ("fishing_marks", "fishing_marks.sh"),
                             ("fish_stock_check", "fish_stock_check.adb"),
                             ("angling_check", "angling_check.adb"),
                             ("fish_stew", "fish_stew.sh"),
                             ("fishing_trip", "fishing_trip.sh"), ("fishing_ice", "fishing_ice.sh"),
                             ("fishing_stores", "fishing_stores.sh"), ("fish_cart", "fish_cart.sh"),
                             ("wildlife_release", "wildlife_check.adb"), ("wildlife_hunt", "wildlife_hunt.sh"),
                             ("early_hauls", "early_hauls.sh")):
            if subprocess.run(["git", "-C", ROOT, "cat-file", "-e", f"{revision}:tools/{source}"],
                              stderr=subprocess.DEVNULL).returncode:
                selected.pop(name, None)
    if args.list:
        for group, names in GROUPS.items():
            print(f"{group:10} {names}")
        print("site_walls      hillside housing and narrow frontages (included in colony_check)")
        print("yard_rim   focused colony_check --yard-rim-only (included in full colony_check)")
        print("load_grip  focused serf_check --load-grip-only (included in full serf_check)")
        print("riding          riding, dismount and stored saddles (included in serf_check)")
        print("building_tools  mallet, thatching fork, paddle and ladder (included in serf_check)")
        print("building_work   construction payments and reload (included in lumber_yard)")
        print("work_shed  workshop construction, reassignment and trestle orders (included in kit_workshop)")
        print("workroom   partitions, local timber and hillside routes (included in kit_workshop)")
        print("winter_compact, winter_scattered   household checks through the first thaw (focused only)")
        print("fishing_compact, fishing_scattered   same settlements with one permitted bank (focused only)")
        print("lake_winter  two working huts through the first ice, a restart and thaw (focused only)")
        print("task_tools      tool exchanges and moving a ladder on day four (included in kit_delivery)")
        print("clearing        whole bushes at paths (included in colony_check)")
        print("square_walks    square walls, landings, build order and reload (included in colony_check)")
        print("wall_joins      square steps, yard corner and hillside bank (included in zone_edges)")
        print("yard_stairs     four completed corner flights and return routes (included in stockyard_sites)")
        print("pastures        modular stables, slopes and shared herds (included in colony_check)")
        print("pen_banks       stable fences against retaining walls (included in colony_check)")
        print("earthwork       in-place cuts, fills and older dirt loads (included in colony_check)")
        print("orchard_sites   household orchard through ripening and a reload (focused only)")
        print("building_crew   shared sites, handover and roof access (included in colony_check)")
        print("housing_surveys  forecast lots, households and street extensions (included in colony_check)")
        print("raze_work       occupied homes, roof access and salvage (included in colony_check)")
        print("orchard         apple trees, harvest, storage and protection (included in colony_check)")
        print("granary_orders  a granary ordered, given up, stuck and removed (included in colony_check)")
        print("growing         growing up in the first households (included in colony_check)")
        print("counsel         the priest's visit, return and report (included in colony_check)")
        print("winter_hunt     hunting for an unsalted winter reserve (included in colony_check)")
        print("farm_orders     spring orders, harvest, cooking and thatching (included in colony_check)")
        print("farm_years      two farms, three winters, rotation and seed counts (long, focused only)")
        print("long_fields     nine long strips, three winters and kitchen deliveries (long, focused only)")
        print("job_kit         tool claims, returns and cooking on reload (included in colony_check)")
        print("cook_hands      tool and ingredient contact, ladle motion (included in serf_check)")
        print(f"Selected ({len(selected)}):", " ".join(selected))
        return 0
    history = ROOT / "obj" / "gate-history"
    if full and revision:
        history.mkdir(parents=True, exist_ok=True)
        with (history / (revision + ".lock")).open("a") as lock:
            # A second periodic invocation rechecks the receipt after the first finishes.
            fcntl.flock(lock, fcntl.LOCK_EX)
            previous = recent_full(revision, history) if args.periodic else None
            if previous:
                print(f"Periodic full gate not due; covered by {previous[:12]}.")
                return 0
            return run_gate(args, selected, revision, history)
    return run_gate(args, selected, revision, history)


def run_gate(args, selected, revision, history):
    full = not args.only
    dest = args.directory or args.out
    directory = dest.resolve() if dest else Path(tempfile.mkdtemp(prefix="castle_gate_")).resolve()
    directory.mkdir(parents=True, exist_ok=True)
    if any(directory.iterdir()):
        raise ValueError(f"destination is not empty: {directory}")
    start = time.monotonic()
    print(f"Gate directory: {directory}", flush=True)
    source = args.resume_from.resolve() if args.resume_from else None
    passed = {}
    if source:
        snapshot(directory, revision)
        passed, lines = prior_passes(source, directory, revision, selected)
    if full and revision:
        (history / revision).write_text("incomplete\n")
    if not source:
        snapshot(directory, revision)
    kind = "full" if full else "focused"
    with (directory / "gate.log").open("w", buffering=1) as summary:
        def report(line):
            print(line, flush=True)
            print(line, file=summary)

        report(f"{kind} gate on {revision or 'working tree'}; {len(selected)} checks; {args.jobs} slots")
        compiler = toolchain() if full and revision else None
        required = {mode: set() for mode in ("release", "debug")}
        complete = set()
        if source:
            report(f"Resuming from {source} with {len(passed)} previous passes and {len(selected) - len(passed)} left")
            for name, line in passed.items():
                shutil.copy2(source / check_log(name), directory / check_log(name))
                report(line)
            for mode in required:
                if f"FAILED build_{mode}.log\n" in lines:
                    continue
                # Keep the original full log separate from this run's
                # partial build, even if this resume is interrupted too.
                saved = directory / f"full_{mode}.log"
                for log in (source / saved.name, source / f"build_{mode}.log"):
                    receipt = build_receipt(log, revision, mode, compiler)
                    if receipt and f"{receipt} {log.name}\n" in lines:
                        shutil.copyfile(log, saved)
                        report(f"{receipt} {saved.name}")
                        complete.add(mode)
                        break
        for key, task in selected.items():
            if key in passed:
                continue
            for mode, name in task.mains:
                required[mode].add(name)
        failed = []
        all_mains = set(required) - complete if full else set()
        modes = [mode for mode, mains in required.items() if mode in all_mains or mains]
        if modes:
            slots = min(len(modes), args.jobs, CPUS)
            workers = max(1, min(CPUS, 12) // slots)
            # Both GPR modes have their own object and executable directories.
            (directory / "bin").mkdir(exist_ok=True)
            (directory / "obj").mkdir(exist_ok=True)
            with ThreadPoolExecutor(max_workers=slots) as pool:
                builds = {}
                for mode in modes:
                    mains = () if mode in all_mains else required[mode]
                    report(f"Building {mode}: {' '.join(sorted(mains)) if mains else 'all mains'}")
                    builds[pool.submit(build, directory, mode, mains, workers)] = mode
                for future in as_completed(builds):
                    mode = builds[future]
                    if not future.result():
                        failed.append(f"build_{mode}")
                        report(f"FAILED build_{mode}.log")
                    elif mode in all_mains and compiler:
                        log = directory / f"build_{mode}.log"
                        receipt = build_receipt(log, revision, mode, compiler)
                        if receipt:
                            report(f"{receipt} {log.name}")
        runnable = {}
        for name, task in selected.items():
            if name in passed:
                continue
            if any(f"build_{mode}" in failed for mode, _ in task.mains):
                report(f"SKIP {name} (required build failed)")
            else:
                runnable[name] = task
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            pending = {pool.submit(run_check, name, task, directory): name
                       for name, task in runnable.items()}
            try:
                for future in as_completed(pending):
                    name = pending[future]
                    ok, seconds, log = future.result()
                    report(f"{'PASS' if ok else 'FAIL'} {name} ({seconds:.1f}s)  {log}")
                    if not ok:
                        failed.append(name)
            except KeyboardInterrupt:
                for future in pending:
                    future.cancel()
                raise
        report(f"Elapsed {time.monotonic() - start:.1f}s")
        if failed:
            report(f"{kind} gate FAILED: {', '.join(sorted(failed))}")
            return 1
        report("gate done: passed" if full else "focused checks passed")
    if full and revision:
        (history / revision).write_text("passed\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"gate: {error}")
