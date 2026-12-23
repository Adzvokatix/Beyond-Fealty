"""Fast checks of the gate runner. Game checks themselves run against real builds."""
from contextlib import redirect_stdout
from io import StringIO
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
import gate


class GateTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.repo = self.base / "repo"
        self.repo.mkdir()
        self.git("init", "-q")
        self.git("config", "user.name", "Gate test")
        self.git("config", "user.email", "gate@localhost")
        self.git("config", "commit.gpgsign", "false")
        (self.repo / ".gitignore").write_text("obj/\n")
        (self.repo / "input").write_text("committed")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        self.enter_patch(patch.object(gate, "ROOT", self.repo))
        self.compiler = self.base / "mock-gcc"
        self.compiler.write_text("fixture")
        self.enter_patch(patch.object(gate.shutil, "which", return_value=str(self.compiler)))

    def enter_patch(self, context):
        value = context.start()
        self.addCleanup(context.stop)
        return value

    def git(self, *args):
        return subprocess.check_output(["git", "-C", self.repo, *args], text=True).strip()

    def invoke(self, *args):
        with patch.object(sys, "argv", ["gate", *map(str, args)]), redirect_stdout(StringIO()):
            return gate.main()

    def test_terrace_available_for_building_and_skipped_before_introduction(self):
        self.assertIn("camp_terrace", gate.GROUPS["building"].split())
        self.assertIn("stable_growth", gate.GROUPS["building"].split())
        self.assertIn("store_floor", gate.GROUPS["building"].split())
        self.assertIn("raze_vacant", gate.GROUPS["building"].split())
        self.assertIn("stable_entry", gate.GROUPS["hauling"].split())
        self.assertEqual(gate.task_list()["stable_entry"], gate.Task(("tools/stable_entry.sh",), (("release", "colony_run"),)))
        self.assertEqual(gate.task_list()["stable_growth"], gate.Task(("tools/stable_growth.sh",), (("release", "colony_run"),)))
        self.assertEqual(gate.task_list()["raze_vacant"], gate.Task(("tools/raze_vacant.sh",), (("release", "colony_run"),)))
        self.assertEqual(gate.task_list()["camp_terrace"].command, ("tools/camp_terrace.sh",))
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("HEAD"), 0)
            self.assertNotIn("camp_terrace", run.call_args.args[1])
            self.assertNotIn("stable_growth", run.call_args.args[1])
            self.assertNotIn("raze_vacant", run.call_args.args[1])
            self.assertNotIn("stable_entry", run.call_args.args[1])
            self.assertNotIn("fallow_dressing", run.call_args.args[1])
            self.assertNotIn("home_check", run.call_args.args[1])

    def test_household_opening_is_in_full_checks_and_long_winters_are_optional(self):
        full = gate.task_list()
        self.assertTrue({"households", "households.debug"} <= full.keys())
        self.assertEqual(full["tent_loans"], gate.Task(("tools/tent_loans.sh",), (("release", "colony_run"),)))
        self.assertTrue({"winter_compact", "winter_scattered", "fishing_compact", "fishing_scattered"}.isdisjoint(full))
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "winter_compact,winter_scattered"), 0)
            self.assertEqual(run.call_args.args[1], {
                "winter_" + layout: gate.Task(("tools/winter_homes.sh", layout), (("release", "colony_run"),))
                for layout in ("compact", "scattered")
            })
            self.assertEqual(self.invoke("--only", "fishing_compact,fishing_scattered"), 0)
            self.assertEqual(run.call_args.args[1], {
                "fishing_" + layout: gate.Task(("tools/winter_homes.sh", layout, "fishing"), (("release", "colony_run"),))
                for layout in ("compact", "scattered")
            })

    def test_wear_checks_both_builds_from_the_first_commit_with_the_tool(self):
        checks = {"wear_check": gate.Task(("./bin/debug/wear_check",), (("debug", "wear_check"),)),
                  "wear_release": gate.Task(("./bin/wear_check",), (("release", "wear_check"),))}
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("HEAD"), 0)
            self.assertTrue(checks.keys().isdisjoint(run.call_args.args[1]))
            (self.repo / "tools").mkdir()
            (self.repo / "tools/wear_check.adb").write_text("fixture")
            self.git("add", "tools/wear_check.adb")
            self.git("commit", "-qm", "wear")
            self.assertEqual(self.invoke("HEAD"), 0)
            for name, task in checks.items():
                self.assertEqual(run.call_args.args[1][name], task)
            self.assertEqual(self.invoke("--only", "wear_check,wear_release"), 0)
            self.assertEqual(run.call_args.args[1], checks)

    def test_earthwork_runs_alone_or_under_colony_check(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "earthwork"), 0)
            self.assertEqual(run.call_args.args[1], {
                "earthwork": gate.Task(("./bin/debug/colony_check", "--earth-only"), (("debug", "colony_check"),))
            })
            self.assertNotIn("earthwork", gate.task_list())

    def test_hillside_and_bush_checks_reuse_full_gate_runs(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "clearing,square_walks,wall_joins,yard_stairs"), 0)
            self.assertEqual(run.call_args.args[1], {
                "clearing": gate.Task(("./bin/debug/colony_check", "--clearing-only"), (("debug", "colony_check"),)),
                "square_walks": gate.Task(("./bin/debug/colony_check", "--square-walks-only"), (("debug", "colony_check"),)),
                "wall_joins": gate.Task(("tools/zone_edges.sh", "--joins-only"), (("release", "colony_run"),)),
                "yard_stairs": gate.Task(("tools/stockyard_sites.sh", "--stairs-only"), (("release", "colony_run"),)),
            })
            self.assertNotIn("clearing", gate.task_list())
            self.assertNotIn("square_walks", gate.task_list())
            self.assertNotIn("wall_joins", gate.task_list())
            self.assertNotIn("yard_stairs", gate.task_list())

    def test_stable_pen_runs_on_its_own(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "pen_banks"), 0)
            self.assertEqual(run.call_args.args[1], {
                "pen_banks": gate.Task(("./bin/debug/colony_check", "--pen-banks-only"), (("debug", "colony_check"),))
            })
            self.assertNotIn("pen_banks", gate.task_list())

    def test_hearth_work_and_gestures(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "hearth_work,hearth_hands,house_fires,pallet_work"), 0)
            tasks = run.call_args.args[1]
            self.assertEqual(tasks["house_fires"], gate.Task(("tools/house_fires.sh",), (("release", "colony_run"),)))
            self.assertIn("house_fires", gate.task_list())
            self.assertEqual(tasks["pallet_work"], gate.Task(("tools/pallet_work.sh",), (("release", "colony_run"),)))
            self.assertIn("pallet_work", gate.GROUPS["building"].split())
            for task, program in (("hearth_work", "colony_check"), ("hearth_hands", "serf_check")):
                self.assertEqual(tasks[task], gate.Task((f"./bin/debug/{program}", "--hearth-only"),
                                                        (("debug", program),)))
                self.assertNotIn(task, gate.task_list())

    def test_farm_orders_and_the_delivery_replay(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "farm_orders,farm_years,farm_growth,fallow_dressing,orchard,orchard_sites,apiary,storage"), 0)
            tasks = run.call_args.args[1]
            self.assertEqual(tasks["farm_orders"], gate.Task(("./bin/debug/colony_check", "--farm-only"),
                                                              (("debug", "colony_check"),)))
            self.assertEqual(tasks["farmstead"], gate.Task(("tools/farmstead.sh",), (("release", "colony_run"),)))
            self.assertEqual(tasks["farm_years"], gate.Task((sys.executable, "tools/farm_years.py"),
                                                             (("release", "colony_run"),)))
            self.assertEqual(tasks["orchard"], gate.Task(("./bin/debug/colony_check", "--orchard-only"),
                                                          (("debug", "colony_check"),)))
            self.assertEqual(tasks["orchard_sites"], gate.Task(("tools/orchard_sites.sh",), (("release", "colony_run"),)))
            self.assertEqual(tasks["apiary"], gate.Task(("tools/apiary.sh",), (("release", "colony_run"),)))
            self.assertEqual(tasks["farm_growth"], gate.Task(("tools/farm_growth.sh",), (("release", "colony_run"),)))
            self.assertIn("farm_growth", gate.task_list())
            replay = gate.Task(("tools/fallow_dressing.sh",), (("release", "colony_run"),))
            self.assertEqual(tasks["fallow_dressing"], replay)
            self.assertEqual(gate.task_list()["fallow_dressing"], replay)
            self.assertEqual(tasks["granary"], gate.Task(("tools/granary.sh",), (("release", "colony_run"),)))
            self.assertIn("granary", gate.task_list())
            self.assertEqual(self.invoke("--only", "granary_orders"), 0)
            self.assertEqual(run.call_args.args[1], {"granary_orders": gate.Task(
                ("./bin/debug/colony_check", "--granary-only"), (("debug", "colony_check"),))})
            self.assertNotIn("granary_orders", gate.task_list())
            self.assertIn("apiary", gate.task_list())
            self.assertNotIn("orchard_sites", gate.task_list())
            self.assertNotIn("orchard", gate.task_list())
            self.assertNotIn("farm_orders", gate.task_list())
            self.assertNotIn("farm_years", gate.task_list())

    def test_clearance_checks_reuse_the_hauling_build(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "hauling"), 0)
            hauling = run.call_args.args[1]
            for name in ("cart_clearance", "timber_clearance", "deer_clearance"):
                replay = gate.Task((f"tools/{name}.sh",), (("release", "colony_run"),))
                self.assertEqual(hauling[name], replay)
                self.assertEqual(self.invoke("--only", name), 0)
                self.assertEqual(run.call_args.args[1], {name: replay})

    def test_load_grip_is_part_of_serf_check_and_can_run_on_its_own(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "load_grip"), 0)
            self.assertEqual(run.call_args.args[1], {
                "load_grip": gate.Task(("./bin/debug/serf_check", "--load-grip-only"), (("debug", "serf_check"),))
            })
            self.assertEqual(self.invoke("HEAD"), 0)
            self.assertIn("serf_check", run.call_args.args[1])
            self.assertNotIn("load_grip", run.call_args.args[1])

    def test_riding_focus_is_already_in_serf_check(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "riding"), 0)
            self.assertEqual(run.call_args.args[1], {
                "riding": gate.Task(("./bin/debug/serf_check", "--riding-only"), (("debug", "serf_check"),))
            })
            self.assertEqual(self.invoke(), 0)
            self.assertIn("serf_check", run.call_args.args[1])
            self.assertNotIn("riding", run.call_args.args[1])

    def test_builder_checks_reuse_existing_full_runs(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "building_work,building_tools,building_crew,raze_work,raze_vacant,store_floor,housing_surveys"), 0)
            self.assertEqual(run.call_args.args[1], {
                "building_crew": gate.Task(("./bin/debug/colony_check", "--crew-only"),
                                           (("debug", "colony_check"),)),
                "housing_surveys": gate.Task(("./bin/debug/colony_check", "--housing-surveys-only"), (("debug", "colony_check"),)),
                "raze_work": gate.Task(("./bin/debug/colony_check", "--raze-only"), (("debug", "colony_check"),)),
                "store_floor": gate.Task(("tools/store_floor.sh",), (("release", "colony_run"),)),
                "raze_vacant": gate.Task(("tools/raze_vacant.sh",), (("release", "colony_run"),)),
                "building_tools": gate.Task(("./bin/debug/serf_check", "--building-tools-only"),
                                            (("debug", "serf_check"),)),
                "building_work": gate.Task(("tools/lumber_yard.sh", "--building-only"), (("release", "colony_run"),))
            })
            self.assertEqual(self.invoke("HEAD"), 0)
            full = run.call_args.args[1]
            self.assertTrue({"serf_check", "colony_check", "lumber_yard", "lumber_yard.debug"} <= full.keys())
            self.assertTrue({"building_tools", "building_work", "building_crew", "raze_work", "housing_surveys"}.isdisjoint(full))

    def test_tool_and_kitchen_groups_are_already_in_full_checks(self):
        with patch.object(gate, "run_gate", return_value=0) as run:
            self.assertEqual(self.invoke("--only", "job_kit,cook_hands,task_tools,kit_delivery,kit_workshop,work_shed,workroom,trestle_tables,bedside_shelves,furniture_store,workshop_supply,timber_demand"), 0)
            self.assertEqual(run.call_args.args[1], {
                "job_kit": gate.Task(("./bin/debug/colony_check", "--kit-only"), (("debug", "colony_check"),)),
                "cook_hands": gate.Task(("./bin/debug/serf_check", "--hands-only"), (("debug", "serf_check"),)),
                "task_tools": gate.Task(("tools/task_tools.sh",), (("release", "colony_run"),)),
                "kit_delivery": gate.Task(("tools/kit_delivery.sh",), (("release", "colony_run"),)),
                "work_shed": gate.Task(("tools/kit_workshop.sh", "--shed-only"), (("release", "colony_run"),)),
                "workshop_supply": gate.Task(("tools/kit_workshop.sh", "--supply-only"), (("release", "colony_run"),)),
                "timber_demand": gate.Task(("tools/kit_workshop.sh", "--timber-only"), (("release", "colony_run"),)),
                "furniture_store": gate.Task(("tools/kit_workshop.sh", "--furniture-only"), (("release", "colony_run"),)),
                "bedside_shelves": gate.Task(("tools/kit_workshop.sh", "--shelves-only"), (("release", "colony_run"),)),
                "trestle_tables": gate.Task(("tools/kit_workshop.sh", "--tables-only"), (("release", "colony_run"),)),
                "workroom": gate.Task(("tools/kit_workshop.sh", "--room-only"), (("release", "colony_run"),)),
                "kit_workshop": gate.Task(("tools/kit_workshop.sh",), (("release", "colony_run"),)),
            })
            self.assertEqual(self.invoke("HEAD"), 0)
            full = run.call_args.args[1]
            self.assertTrue({"serf_check", "colony_check", "kit_delivery", "kit_workshop", "trestle_tables", "bedside_shelves", "furniture_store", "workshop_supply", "timber_demand"} <= full.keys())
            self.assertTrue({"job_kit", "cook_hands", "task_tools", "work_shed", "workroom"}.isdisjoint(full))

    def test_scenarios_share_the_machine_and_stress_keeps_distinct_counts(self):
        tasks = gate.task_list()
        for cpus, name, expected in [(8, "corner_store", "1"), (32, "corner_store.debug", "2"),
                                     (32, "stress", "4"), (8, "stress", "1")]:
            with self.subTest(cpus=cpus, name=name), patch.object(gate, "CPUS", cpus), \
                    patch.object(gate, "execute", return_value=0) as execute:
                gate.run_check(name, tasks[name], self.repo)
                self.assertEqual(execute.call_args.args[3]["CASTLE_RUN_WORKERS"], expected)

    def test_snapshot_and_parallel_selection(self):
        (self.repo / "input").write_text("working")
        (self.repo / "new").touch()
        fixture = {k: gate.Task((), ()) for k in ("a", "b")}
        self.enter_patch(patch.object(gate, "task_list", return_value=fixture))
        rendezvous = threading.Barrier(2)

        def run(name, task, directory):
            self.assertEqual((directory / "input").read_text(), "working")
            self.assertTrue((directory / "new").exists())
            rendezvous.wait(timeout=5)  # both tasks must actually run concurrently
            return name != "b", 0, name + ".log"

        self.enter_patch(patch.object(gate, "run_check", side_effect=run))
        build = self.enter_patch(patch.object(gate, "build"))
        output = self.base / "out"
        self.assertEqual(self.invoke("--only", "a,b,a", "--jobs", "2", "--out", output), 1)
        self.assertIn("focused gate FAILED: b", (output / "gate.log").read_text())
        build.assert_not_called()
        self.assertFalse((self.repo / "obj/gate-history").exists())

    def test_failed_build_skips_only_its_dependents(self):
        fixture = {"game": gate.Task((), (("release", "colony_run"),)), "data": gate.Task((), ())}
        self.enter_patch(patch.object(gate, "task_list", return_value=fixture))
        build = self.enter_patch(patch.object(gate, "build", return_value=False))
        run = self.enter_patch(patch.object(gate, "run_check", return_value=(True, 0, "data.log")))
        output = self.base / "out"
        self.assertEqual(self.invoke("--only", "game,data", "--out", output), 1)
        build.assert_called_once_with(output, "release", {"colony_run"}, min(gate.CPUS, 12))
        self.assertEqual(run.call_count, 1)
        self.assertEqual(run.call_args.args[0], "data")
        self.assertIn("SKIP game", (output / "gate.log").read_text())

    def test_resume_rebuilds_and_keeps_only_complete_passes_for_this_commit(self):
        tasks = {name: gate.Task((), ()) for name in ("a", "b", "c", "d", "e")}
        self.enter_patch(patch.object(gate, "task_list", return_value=tasks))
        rev = self.git("rev-parse", "HEAD")
        old = self.base / "stopped"
        old.mkdir()
        gate.snapshot(old, rev)
        (old / "gate.log").write_text(
            f"full gate on {rev}; 5 checks; 4 slots\n"
            "PASS a (1.0s)  a.log\nFAIL b (1.1s)  b.log\n"
            "PASS c (1.2s)  c.log\nPASS d (1.3s)  wrong.log\nPASS e (1.4s)  e.log")
        for name in ("a", "b", "d", "e"):
            (old / f"{name}.log").write_text("old result")
        # c is missing its log, d has the wrong log and e was cut off.
        (old / "bin").mkdir()
        (old / "bin/stale").touch()
        out = self.base / "resumed"
        build = self.enter_patch(patch.object(gate, "build", return_value=True))
        run = self.enter_patch(patch.object(gate, "run_check", return_value=(True, 2, "new.log")))
        self.assertEqual(self.invoke("HEAD", "--resume-from", old, "--out", out), 0)
        self.assertCountEqual([c.args[0] for c in run.call_args_list], ["b", "c", "d", "e"])
        self.assertCountEqual([c.args[1] for c in build.call_args_list], ["debug", "release"])
        self.assertFalse((out / "bin/stale").exists())
        self.assertEqual((out / "a.log").read_text(), "old result")
        self.assertIn("PASS a (1.0s)  a.log", (out / "gate.log").read_text())
        self.assertEqual((self.repo / "obj/gate-history" / rev).read_text(), "passed\n")
        with self.assertRaisesRegex(ValueError, "unfinished full gate"):
            self.invoke("HEAD", "--resume-from", out, "--out", self.base / "complete")

    def assert_builds(self, expected):
        commands = [call.args[0] for call in self.execute.call_args_list]
        self.assertCountEqual([[arg for arg in command if not arg.startswith("-j")] for command in commands],
                              [gate.build_command(mode) + mains for mode, mains in expected.items()])

    def interrupted_build(self, debug_output="debug built", debug_status=0):
        # Only the release scenario still needs to run after a clean build.
        tasks = {"a": gate.Task((), (("debug", "serf_check"),)),
                 "b": gate.Task((), (("release", "design_dump"),)),
                 "c": gate.Task((), (("release", "colony_run"),))}
        self.enter_patch(patch.object(gate, "task_list", return_value=tasks))

        def compile_fixture(command, directory, log):
            if "-XCASTLE_MODE=debug" in command:
                log.write_text(debug_output)
                return debug_status
            log.write_text("release built")
            return 0

        def check(name, task, directory):
            log = gate.check_log(name)
            (directory / log).write_text("ran")
            return name != "c", 1, log

        self.execute = self.enter_patch(patch.object(gate, "execute", side_effect=compile_fixture))
        self.run_check = self.enter_patch(patch.object(gate, "run_check", side_effect=check))
        old = self.base / "first"
        self.assertEqual(self.invoke("HEAD", "--out", old), 1)
        self.assert_builds({"debug": [], "release": []})
        return old

    def resume_build(self, old, name, expected, status=1):
        self.execute.reset_mock()
        self.run_check.reset_mock()
        out = self.base / name
        self.assertEqual(self.invoke("HEAD", "--resume-from", old, "--out", out, "--jobs", 1), status)
        self.assert_builds(expected)
        return out

    def test_verified_full_builds_survive_two_resumes_without_reusing_outputs(self):
        old = self.interrupted_build()
        (old / "bin/stale").touch()
        (old / "obj/stale").touch()
        pending = {"release": ["colony_run.adb"]}
        middle = self.resume_build(old, "middle", pending)
        self.assertFalse((middle / "bin/stale").exists())
        self.assertFalse((middle / "obj/stale").exists())
        self.assertEqual([call.args[0] for call in self.run_check.call_args_list], ["c"])
        self.run_check.side_effect = None
        self.run_check.return_value = (True, 1, "c.log")
        last = self.resume_build(middle, "last", pending, status=0)
        self.assertEqual((last / "full_debug.log").read_text(), "debug built")
        self.assertEqual((last / "full_release.log").read_text(), "release built")

    def test_warning_build_cannot_cover_a_mode(self):
        old = self.interrupted_build("source.adb: warning: unused")
        self.assertNotIn("FULL_BUILD debug", (old / "gate.log").read_text())
        expected = {"debug": [], "release": ["colony_run.adb"]}
        self.resume_build(old, "warning", expected)
        self.assertIn("SKIP a", (old / "gate.log").read_text())

    def test_nonzero_exit_cannot_cover_a_mode_even_with_clean_output(self):
        old = self.interrupted_build(debug_status=1)
        self.assertNotIn("FULL_BUILD debug", (old / "gate.log").read_text())
        self.resume_build(old, "failed", {"debug": [], "release": ["colony_run.adb"]})

    def test_changed_build_evidence_invalidates_only_its_mode(self):
        old = self.interrupted_build()
        self.compiler.write_text("changed")
        self.resume_build(old, "compiler", {"debug": [], "release": []})
        self.compiler.write_text("fixture")
        with patch.dict(os.environ, GPR_PROJECT_PATH="changed"):
            self.resume_build(old, "config", {"debug": [], "release": []})
        log = old / "build_debug.log"
        expected = {"debug": [], "release": ["colony_run.adb"]}
        summary = old / "gate.log"
        original = summary.read_text()
        summary.write_text(original.replace("FULL_BUILD debug", "INCOMPLETE debug"))
        self.resume_build(old, "no-receipt", expected)
        summary.write_text(original)
        log.write_text("changed")
        self.resume_build(old, "edited", expected)
        log.unlink()
        self.resume_build(old, "missing", expected)
        (old / "copy").write_text("debug built")
        log.symlink_to("copy")
        self.resume_build(old, "linked", expected)

    def test_resume_rejects_different_revision_edited_source_or_focused_log(self):
        old = self.base / "old"
        old.mkdir()
        rev = self.git("rev-parse", "HEAD")
        gate.snapshot(old, rev)
        log = old / "gate.log"
        tasks = {"a": gate.Task((), ())}
        self.enter_patch(patch.object(gate, "task_list", return_value=tasks))
        build = self.enter_patch(patch.object(gate, "build"))
        for label, kind, commit in [("focus", "focused", rev), ("other", "full", "a" * 40)]:
            log.write_text(f"{kind} gate on {commit}; 1 checks; 1 slots\n")
            with self.assertRaisesRegex(ValueError, "same commit"):
                self.invoke("HEAD", "--resume-from", old, "--out", self.base / label)
        log.write_text(f"full gate on {rev}; 1 checks; 1 slots\n")
        (old / "input").write_text("edited")
        with self.assertRaisesRegex(ValueError, "source changed"):
            self.invoke("HEAD", "--resume-from", old, "--out", self.base / "dirty")
        build.assert_not_called()
        self.assertFalse((self.repo / "obj/gate-history" / rev).exists())

    def test_periodic_uses_only_successful_commit_gates(self):
        (self.repo / "tools").mkdir()
        (self.repo / "tools/gate.py").touch()
        self.git("add", ".")
        self.git("commit", "-qm", "new gate")
        (self.repo / "input").write_text("uncommitted")
        self.enter_patch(patch.object(gate, "task_list", return_value={"data": gate.Task((), ())}))
        self.enter_patch(patch.object(gate, "build", return_value=True))
        run = self.enter_patch(patch.object(gate, "run_check", return_value=(False, 0, "data.log")))
        self.assertEqual(self.invoke("--periodic", "--out", self.base / "failed"), 1)
        run.return_value = (True, 0, "data.log")
        out = self.base / "full"
        self.assertEqual(self.invoke("--periodic", "--out", out), 0)
        self.assertEqual((out / "input").read_text(), "committed")
        self.assertEqual(self.invoke("--periodic", "--out", out), 0)  # no new run
        self.assertEqual(run.call_count, 2)
        run.return_value = (False, 0, "data.log")
        self.assertEqual(self.invoke("HEAD", self.base / "forced"), 1)
        run.return_value = (True, 0, "data.log")
        self.assertEqual(self.invoke("--periodic", "--out", self.base / "retry"), 0)
        self.assertEqual(run.call_count, 4)
        first = self.git("rev-parse", "HEAD")
        history = self.repo / "obj/gate-history"
        for count in range(1, 6):
            self.git("commit", "--allow-empty", "-qm", str(count))
            revision = self.git("rev-parse", "HEAD")
            self.assertEqual(gate.recent_full(revision, history), first if count < 5 else None)
        old = time.time() - 8 * 86400
        os.utime(history / first, (old, old))
        self.assertIsNone(gate.recent_full(self.git("rev-parse", "HEAD~4"), history))
        self.assertEqual(gate.recent_full(first, history), first)


if __name__ == "__main__":
    unittest.main()
