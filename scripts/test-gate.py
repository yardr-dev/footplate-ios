#!/usr/bin/env python3
"""Exercise .yardr/test with fake xcodebuild, xcrun, flock and yardr: its failure
diagnosis, the script tests it runs ahead of xcodebuild, when it leaves the
simulator out, the appearance it sets on the simulator, its compute ticket
wrapping, its refusal of a bare <X>_SHOTS_DIR, and its quiet-timeout fuse."""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parent.parent / ".yardr" / "test"


STUB_XCODEBUILD = r'''#!/usr/bin/env python3
import os
import signal
import sys
import time
from pathlib import Path

Path(os.environ["TEST_ARGV_LOG"]).write_text("\n".join(sys.argv[1:]) + "\n")
with Path(os.environ["TEST_SIM_LOG"]).open("a") as output:
    output.write("xcodebuild\n")
with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
    output.write("xcodebuild\n" if os.environ.get("TEST_LOCKED") == "1" else "xcodebuild, unlocked\n")
bundle = sys.argv[sys.argv.index("-resultBundlePath") + 1]
mode = os.environ.get("TEST_GATE_MODE", "pass")
if mode != "nobundle-fail":
    Path(bundle).mkdir(parents=True)
# The pid comes last: the stand-in sleep holds the gate's quiet clock until it
# is written, so a slow start is not counted as silence, and a stub that is to
# ignore the fuse's TERM already does so when the clock starts.
if mode == "ignore-term":
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
Path(os.environ["TEST_PID_LOG"]).write_text(f"{os.getpid()}\n")
if mode == "pass":
    print("Executed 417 tests, with 0 failures (0 unexpected)")
    print("** TEST SUCCEEDED **")
elif mode == "empty-pass":
    print("** TEST SUCCEEDED **")
elif mode == "mute-fail" or mode == "nobundle-fail":
    print("Testing failed:")
    print("** TEST FAILED **")
    sys.exit(65)
elif mode == "named-fail":
    print("Test Case '-[FootplateTests.FooTests testBar]' failed (0.001 seconds).")
    print("Testing failed:")
    print("** TEST FAILED **")
    sys.exit(65)
elif mode == "silent":
    print("Building target Footplate", flush=True)
    time.sleep(60)
    with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
        output.write("xcodebuild slept out\n")
elif mode == "active":
    for step in range(5):
        print(f"step {step}", flush=True)
        time.sleep(1)
    print("Executed 417 tests, with 0 failures (0 unexpected)", flush=True)
    print("** TEST SUCCEEDED **", flush=True)
elif mode == "ignore-term":
    print("Building target Footplate", flush=True)
    time.sleep(60)
    with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
        output.write("xcodebuild slept out\n")
else:
    sys.exit("unexpected TEST_GATE_MODE")
'''


STUB_XCRUN = r'''#!/usr/bin/env python3
import os
import sys
from pathlib import Path

if sys.argv[1] == "simctl" and sys.argv[2] in ("shutdown", "bootstatus", "ui"):
    what = " ".join(sys.argv[1:])
    # A call to the simulator outside the lock would hit another run's.
    if os.environ.get("TEST_LOCKED") != "1":
        what = "unlocked: " + what
    with Path(os.environ["TEST_SIM_LOG"]).open("a") as output:
        output.write(what + "\n")
    # simctl ends a shutdown of a simulator that is down already in 149.
    sys.exit(149 if sys.argv[2] == "shutdown" else 0)
if sys.argv[1] == "xcresulttool":
    with Path(os.environ["TEST_XCRUN_LOG"]).open("a") as output:
        output.write("\n".join(sys.argv[1:]) + "\n")
    if os.environ.get("TEST_SUMMARY_MODE") == "unreadable":
        print("{}")
    else:
        print(os.environ["TEST_SUMMARY"])
    sys.exit(0)
sys.exit("unexpected xcrun arguments")
'''


STUB_FLOCK = r'''#!/usr/bin/env python3
import os
import sys
from pathlib import Path

order = Path(os.environ["TEST_ORDER_LOG"])
args = sys.argv[1:]
options = {}
while args and args[0].startswith("-"):
    option = args.pop(0)
    options[option] = args.pop(0) if option in ("-w", "-E") else None
if "-s" in options:
    # The probe (-n) says whether a run is on the simulator, the other waits.
    if "-n" not in options:
        with order.open("a") as output:
            output.write("wait\n")
    os.execvp(args[1], args[1:])
# Another run has the lock for the first TEST_LOCK_TAKEN tries.
tries = order.read_text().splitlines().count("taken") if order.exists() else 0
taken = tries < int(os.environ.get("TEST_LOCK_TAKEN", "0"))
with order.open("a") as output:
    output.write("taken\n" if taken else "lock\n")
if taken:
    if options.get("-w") != "5":
        sys.exit("a taken lock should be waited for 5 seconds, not " + str(options.get("-w")))
    sys.exit(int(options.get("-E") or 1))
os.environ["TEST_LOCKED"] = "1"
os.execvp(args[1], args[1:])
'''


STUB_YARDR = r'''#!/usr/bin/env python3
import os
import sys
from pathlib import Path

mode = os.environ.get("TEST_YARDR_MODE", "ok")
if sys.argv[1:] == ["compute", "--help"]:
    if mode == "old":
        print("Usage:\n  yardr [command]")
        sys.exit(0)
    print("Usage:\n  yardr compute [flags] -- <command> [args...]")
    sys.exit(0)
if len(sys.argv) >= 2 and sys.argv[1] == "compute":
    Path(os.environ["TEST_YARDR_LOG"]).write_text("\n".join(sys.argv[1:]) + "\n")
    with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
        output.write("ticket\n")
    if os.environ.get("TEST_YARDR_WAIT") == "1":
        print("compute: wait started at 1700000000", file=sys.stderr)
        print("compute: waited 5 s", file=sys.stderr)
    sep = sys.argv.index("--")
    cmd = sys.argv[sep + 1 :]
    os.execvp(cmd[0], cmd)
sys.exit("unexpected yardr arguments: " + " ".join(sys.argv[1:]))
'''


STUB_SLEEP = r'''#!/bin/sh
# Only the quiet watch sleeps: its clock starts once the stub xcodebuild is up.
while [ ! -s "$TEST_PID_LOG" ]; do /bin/sleep 0.1; done
exec /bin/sleep "$@"
'''


# Each of these stands in for the script test of the same name that the gate
# runs from the repository's scripts/ before xcodebuild: it logs its name,
# and exits 7 where TEST_SCRIPT_FAIL names it. The real three would run the
# gate again.
SCRIPT_TESTS = ["test-fake-edge.py", "test-gate.py", "test-sims-down.py", "test-testflight.py"]

STUB_SCRIPT_TEST = r'''import os
import sys
from pathlib import Path

name = Path(sys.argv[0]).name
with Path(os.environ["TEST_SCRIPT_LOG"]).open("a") as output:
    output.write(name + "\n")
if os.environ.get("TEST_SCRIPT_FAIL") == name:
    print("FAIL: " + name + " broke")
    sys.exit(7)
'''


# Shaped like the real 21:23:54 killed-host summary (footplate-ios-ara3): the
# run failed, the crashed test counts failed in the bundle, and the bundle
# names the kill its stdout never did.
CANNED_SUMMARY = """{
  "failedTests" : 1,
  "passedTests" : 11,
  "result" : "Failed",
  "skippedTests" : 0,
  "testFailures" : [
    {
      "failureText" : "Test crashed with signal kill.",
      "targetName" : "FootplateTests",
      "testName" : "testCrewScreensRender()"
    }
  ]
}
"""


class GateDiagnosisTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        shutil.copy2(SCRIPT, self.repo / "test")
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for name, text in [
            ("xcodebuild", STUB_XCODEBUILD),
            ("xcrun", STUB_XCRUN),
            ("flock", STUB_FLOCK),
            ("yardr", STUB_YARDR),
            ("sleep", STUB_SLEEP),
        ]:
            stub = self.bin / name
            stub.write_text(text)
            stub.chmod(0o755)
        self.scripts = self.repo / "scripts"
        self.scripts.mkdir()
        for name in SCRIPT_TESTS:
            (self.scripts / name).write_text(STUB_SCRIPT_TEST)
        # The real one: in a tree that is no repository it says to run.
        shutil.copy2(SCRIPT.parent.parent / "scripts" / "simulator-needed", self.scripts)
        self.argv_log = self.root / "xcodebuild-argv"
        self.pid_log = self.root / "xcodebuild-pid"
        self.xcrun_log = self.root / "xcrun-calls"
        self.sim_log = self.root / "sim-calls"
        self.script_log = self.root / "script-tests"
        self.yardr_log = self.root / "yardr-argv"
        # The lock, the tickets and xcodebuild, in the order they came.
        self.order_log = self.root / "order"

    def environment(self):
        # The caller's own screenshot directories, landing flag and quiet fuse
        # stay out: a bare shots dir is refused, and tests that set the others
        # say so. So does the caller's git: a yard session's points at the
        # yard's hooks, and a hook's at its own repository.
        env = {
            key: value
            for key, value in os.environ.items()
            if not key.endswith("_SHOTS_DIR")
            and not key.startswith("GIT_")
            and key not in ("YARDR_LANDING", "FOOTPLATE_GATE_QUIET")
        }
        env.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        return env

    def git(self, *args):
        return subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@t", *args],
            cwd=self.repo,
            env=self.environment(),
            check=True,
            text=True,
            capture_output=True,
        ).stdout.strip()

    def run_gate(self, *args, **extra_env):
        env = self.environment()
        env.update(
            {
                "PATH": str(self.bin) + os.pathsep + env["PATH"],
                "TEST_ARGV_LOG": str(self.argv_log),
                "TEST_PID_LOG": str(self.pid_log),
                "TEST_XCRUN_LOG": str(self.xcrun_log),
                "TEST_SIM_LOG": str(self.sim_log),
                "TEST_SCRIPT_LOG": str(self.script_log),
                "TEST_YARDR_LOG": str(self.yardr_log),
                "TEST_ORDER_LOG": str(self.order_log),
                "TEST_SUMMARY": CANNED_SUMMARY,
            }
        )
        env.update(extra_env)
        return subprocess.run(
            ["sh", str(self.repo / "test"), *args],
            cwd=self.repo,
            env=env,
            text=True,
            capture_output=True,
        )

    def bundle_path(self):
        argv = self.argv_log.read_text().splitlines()
        return Path(argv[argv.index("-resultBundlePath") + 1])

    def script_tests_run(self):
        return self.script_log.read_text().splitlines() if self.script_log.exists() else []

    def test_mute_failure_prints_summary_and_keeps_bundle(self):
        result = self.run_gate(TEST_GATE_MODE="mute-fail")

        self.assertEqual(result.returncode, 65, result.stderr)
        bundle = self.bundle_path()
        self.assertIn(f"bundle: {bundle}", result.stderr)
        self.assertTrue(bundle.is_dir(), "a failed run should keep its bundle")
        self.assertIn("xcresulttool", self.xcrun_log.read_text())
        self.assertIn('"result" : "Failed"', result.stderr)
        self.assertIn('"failureText" : "Test crashed with signal kill."', result.stderr)
        self.assertIn('"testName" : "testCrewScreensRender()"', result.stderr)

    def test_named_failure_prints_path_only(self):
        result = self.run_gate(TEST_GATE_MODE="named-fail")

        self.assertEqual(result.returncode, 65, result.stderr)
        bundle = self.bundle_path()
        self.assertIn(f"bundle: {bundle}", result.stderr)
        self.assertTrue(bundle.is_dir(), "a failed run should keep its bundle")
        self.assertFalse(self.xcrun_log.exists(), "xcresulttool should not run")
        self.assertNotIn('"result"', result.stderr)

    def test_success_removes_temp_dir(self):
        result = self.run_gate(TEST_GATE_MODE="pass")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.bundle_path().exists(), "a pass should remove its bundle")
        self.assertFalse(self.xcrun_log.exists(), "xcresulttool should not run")
        self.assertEqual(self.script_tests_run(), SCRIPT_TESTS)
        # A UI test that failed or was killed can leave the simulator sideways,
        # so the run shuts it down and boots it anew, and one that is down
        # already does not stop the run. A by-hand UI walk can leave it in light,
        # so the run sets dark on it, once it is up and before the tests start.
        argv = self.argv_log.read_text().splitlines()
        sim = argv[argv.index("-destination") + 1].split("id=")[1]
        self.assertEqual(
            self.sim_log.read_text().splitlines(),
            [
                f"simctl shutdown {sim}",
                f"simctl bootstatus {sim} -b",
                f"simctl ui {sim} appearance dark",
                "xcodebuild",
            ],
        )

    def test_failure_without_bundle_says_so(self):
        result = self.run_gate(TEST_GATE_MODE="nobundle-fail")

        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertIn("no result bundle was written", result.stderr)
        self.assertFalse(self.xcrun_log.exists(), "xcresulttool should not run")

    def test_unreadable_summary_says_so(self):
        result = self.run_gate(TEST_GATE_MODE="mute-fail", TEST_SUMMARY_MODE="unreadable")

        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertIn("summary is unreadable", result.stderr)

    def test_named_run_threads_the_suite_and_counts(self):
        result = self.run_gate("PushRegisterTests", TEST_GATE_MODE="pass")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("-only-testing:FootplateTests/PushRegisterTests", self.argv_log.read_text())
        self.assertEqual(self.script_tests_run(), SCRIPT_TESTS, "a named run runs them too")

    def test_named_run_without_executed_line_fails(self):
        result = self.run_gate("PushRegisterTests", TEST_GATE_MODE="empty-pass")

        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("no tests ran", result.stderr)
        self.assertFalse(self.bundle_path().exists())

    def test_a_failing_script_test_stops_the_gate_before_xcodebuild(self):
        # Each script in turn on a bare run, then one on a named run: the first
        # failing script is named, with its status, and the run ends there,
        # before the later scripts and before the simulator is touched.
        for args, failing in [
            ((), "test-fake-edge.py"),
            ((), "test-gate.py"),
            ((), "test-testflight.py"),
            (("PushRegisterTests",), "test-gate.py"),
        ]:
            with self.subTest(args=args, failing=failing):
                self.script_log.unlink(missing_ok=True)
                self.argv_log.unlink(missing_ok=True)

                result = self.run_gate(*args, TEST_GATE_MODE="pass", TEST_SCRIPT_FAIL=failing)

                self.assertEqual(result.returncode, 7, result.stderr)
                self.assertIn(f"SCRIPT TEST FAILED (exit 7): scripts/{failing}", result.stderr)
                self.assertEqual(self.script_tests_run(), SCRIPT_TESTS[: SCRIPT_TESTS.index(failing) + 1])
                self.assertFalse(self.argv_log.exists(), "xcodebuild should not run")

    def test_no_script_tests_fail_the_gate(self):
        # A glob that matches nothing is no pass: a gate that ran no script
        # tests would look the same as one whose script tests all passed.
        for stub in self.scripts.glob("test-*.py"):
            stub.unlink()

        result = self.run_gate(TEST_GATE_MODE="pass")

        self.assertNotEqual(result.returncode, 0, result.stderr)
        self.assertIn("SCRIPT TEST FAILED", result.stderr)
        self.assertIn("scripts/test-*.py", result.stderr)
        self.assertFalse(self.argv_log.exists(), "xcodebuild should not run")

    def test_a_document_alone_leaves_the_simulator_out_of_a_bare_run(self):
        # A repository whose one change since origin/main is a document. A bare
        # run passes with no ticket, lock, simulator or xcodebuild; a landing
        # and a named suite run them as ever.
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("commit", "-qm", "base")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        base = self.git("rev-parse", "--short", "HEAD")
        (self.repo / "docs").mkdir()
        (self.repo / "docs" / "note.md").write_text("a note\n")
        for args, env, runs in [
            ((), {}, False),
            ((), {"YARDR_LANDING": "1"}, True),
            (("PushRegisterTests",), {}, True),
        ]:
            with self.subTest(args=args, env=env):
                logs = (self.argv_log, self.yardr_log, self.order_log, self.sim_log)
                for log in (*logs, self.script_log):
                    log.unlink(missing_ok=True)

                result = self.run_gate(*args, TEST_GATE_MODE="pass", **env)

                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.script_tests_run(), SCRIPT_TESTS)
                for log in logs:
                    self.assertEqual(log.exists(), runs, log.name)
                if not runs:
                    self.assertIn(
                        f"test: simulator left out: only documents changed since {base}; the landing runs it\n"
                        "test: .yardr/test: pass\n",
                        result.stdout,
                    )

    def test_a_bare_shots_dir_stops_the_gate_before_anything_runs(self):
        # xcodebuild drops a variable that lacks the TEST_RUNNER_ prefix, so a
        # bare <X>_SHOTS_DIR would pass the run with its PNGs nowhere. The gate
        # refuses it first, ahead of the script tests, the lock and xcodebuild,
        # and names the form that arrives. The last row is the one run that goes
        # on, with everything that is no bare name set at once: the prefixed
        # form, a bare name beside its prefixed twin, a name that only ends like
        # one and a value that only reads like one. A refusal there names which.
        crew = {"CREW_SHOTS_DIR": "/tmp/x"}
        for args, env, refused in [
            (("CrewScreenshotTests",), crew, ["CREW_SHOTS_DIR"]),
            ((), crew, ["CREW_SHOTS_DIR"]),
            (("CrewScreenshotTests",), {**crew, "LINE_SHOTS_DIR": "/tmp/y"}, ["CREW_SHOTS_DIR", "LINE_SHOTS_DIR"]),
            (("CrewScreenshotTests",), {**crew, "TEST_RUNNER_LINE_SHOTS_DIR": "/tmp/y"}, ["CREW_SHOTS_DIR"]),
            (("CrewScreenshotTests",), {"CREW_SHOTS_DIR": ""}, ["CREW_SHOTS_DIR"]),
            (
                ("CrewScreenshotTests",),
                {
                    "TEST_RUNNER_CREW_SHOTS_DIR": "/tmp/x",
                    "LINE_SHOTS_DIR": "/tmp/y",
                    "TEST_RUNNER_LINE_SHOTS_DIR": "/tmp/z",
                    "DECISION_SHOTS_DIRS": "/tmp/w",
                    "NOTE": "one line\nPAIR_SHOTS_DIR=/tmp/v",
                },
                [],
            ),
        ]:
            with self.subTest(args=args, env=env):
                self.script_log.unlink(missing_ok=True)
                self.argv_log.unlink(missing_ok=True)

                result = self.run_gate(*args, TEST_GATE_MODE="pass", **env)

                if not refused:
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(self.script_tests_run(), SCRIPT_TESTS)
                    self.assertTrue(self.argv_log.exists(), "xcodebuild should run")
                    continue
                self.assertEqual(result.returncode, 1, result.stderr)
                # One line per refused name, in no set order, each leading with
                # the name and naming the prefixed form.
                named = sorted(line.split()[0] for line in result.stderr.splitlines())
                self.assertEqual(named, sorted(refused), result.stderr)
                for name in refused:
                    self.assertIn(f"TEST_RUNNER_{name}", result.stderr)
                self.assertEqual(self.script_tests_run(), [], "no script test should run")
                self.assertFalse(self.argv_log.exists(), "xcodebuild should not run")

    def test_takes_a_compute_ticket_and_passes_wait_lines_to_stderr(self):
        result = self.run_gate(TEST_GATE_MODE="pass", TEST_YARDR_WAIT="1")

        self.assertEqual(result.returncode, 0, result.stderr)
        yardr_argv = self.yardr_log.read_text().splitlines()
        self.assertEqual(
            yardr_argv[:5],
            ["compute", "--why", "footplate-ios-gate", "--", "flock"],
            yardr_argv,
        )
        # A run that queues for its ticket with the lock held deadlocks with a
        # landing, which waits for the lock with its ticket held.
        self.assertEqual(
            self.order_log.read_text().splitlines(), ["wait", "ticket", "lock", "xcodebuild"]
        )
        self.assertIn("compute: wait started at 1700000000", result.stderr)
        self.assertIn("compute: waited 5 s", result.stderr)
        self.assertNotIn("compute: wait started at", result.stdout)
        self.assertNotIn("compute: waited 5 s", result.stdout)

    def test_a_simulator_taken_while_queueing_gives_the_ticket_back(self):
        # The status that comes through is xcodebuild's, not flock's own 97.
        result = self.run_gate(TEST_GATE_MODE="mute-fail", TEST_LOCK_TAKEN="1")

        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertEqual(
            self.order_log.read_text().splitlines(),
            ["wait", "ticket", "taken", "wait", "ticket", "lock", "xcodebuild"],
        )
        self.assertIn("the simulator was taken while this run waited for its ticket", result.stderr)

    def test_landing_sets_the_landing_compute_class(self):
        result = self.run_gate(TEST_GATE_MODE="pass", YARDR_LANDING="1")

        self.assertEqual(result.returncode, 0, result.stderr)
        yardr_argv = self.yardr_log.read_text().splitlines()
        self.assertEqual(
            yardr_argv[:7],
            ["compute", "--why", "footplate-ios-gate", "--class", "landing", "--", "flock"],
            yardr_argv,
        )

    def test_runs_without_a_ticket_when_yardr_is_absent_or_older(self):
        # Absent: drop the stub and any PATH directory holding a real yardr,
        # keeping python3 reachable so the script tests still run.
        with self.subTest(case="absent"):
            (self.bin / "yardr").unlink()
            filtered = [
                d
                for d in os.environ["PATH"].split(os.pathsep)
                if d and not (Path(d) / "yardr").is_file()
            ]
            path = os.pathsep.join([str(self.bin), *filtered])
            if shutil.which("python3", path=path) is None:
                (self.bin / "python3").symlink_to(sys.executable)

            result = self.run_gate(TEST_GATE_MODE="pass", PATH=path)

            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("test: yardr compute unavailable, running without a ticket", result.stderr)
            self.assertTrue(self.argv_log.exists(), "xcodebuild should run")
            self.assertFalse(self.yardr_log.exists(), "yardr compute should not run")

        # Older yardr: answers `compute --help` with root help and exit 0.
        with self.subTest(case="older"):
            stub = self.bin / "yardr"
            stub.write_text(STUB_YARDR)
            stub.chmod(0o755)
            self.argv_log.unlink(missing_ok=True)
            self.yardr_log.unlink(missing_ok=True)

            result = self.run_gate(TEST_GATE_MODE="pass", TEST_YARDR_MODE="old")

            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("test: yardr compute unavailable, running without a ticket", result.stderr)
            self.assertTrue(self.argv_log.exists(), "xcodebuild should run")
            self.assertFalse(self.yardr_log.exists(), "yardr compute should not run")

    def test_silent_xcodebuild_stops_with_exit_2_and_keeps_tmpdir(self):
        result = self.run_gate(TEST_GATE_MODE="silent", FOOTPLATE_GATE_QUIET="2")

        bundle = self.bundle_path()
        tmpdir = bundle.parent
        self.addCleanup(shutil.rmtree, tmpdir, ignore_errors=True)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertNotIn("slept out", self.order_log.read_text(), "the fuse should end xcodebuild, not its own sleep")
        self.assertIn(
            f"gate: xcodebuild made no output for 2 s and was stopped: could not run (the machine, not the change); bundle: {bundle}",
            result.stderr,
        )
        self.assertNotIn("TEST FAILED", result.stderr)
        self.assertFalse(self.xcrun_log.exists(), "xcresulttool should not run")
        self.assertTrue(tmpdir.is_dir(), "a quiet-stopped run should keep its tmpdir")
        self.assertTrue((tmpdir / "quiet").is_file())
        pid = int(self.pid_log.read_text().strip())
        self.assertEqual(int((tmpdir / "xcodebuild.pid").read_text().strip()), pid)
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)

    def test_active_xcodebuild_passes_under_short_quiet_limit(self):
        result = self.run_gate(TEST_GATE_MODE="active", FOOTPLATE_GATE_QUIET="2")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.bundle_path().exists(), "a pass should remove its tmpdir")
        self.assertNotIn("made no output", result.stderr)

    def test_silent_xcodebuild_ignoring_term_is_killed_and_exits_2(self):
        result = self.run_gate(TEST_GATE_MODE="ignore-term", FOOTPLATE_GATE_QUIET="2")

        bundle = self.bundle_path()
        tmpdir = bundle.parent
        self.addCleanup(shutil.rmtree, tmpdir, ignore_errors=True)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertNotIn("slept out", self.order_log.read_text(), "the fuse should end xcodebuild, not its own sleep")
        self.assertIn(
            f"gate: xcodebuild made no output for 2 s and was stopped: could not run (the machine, not the change); bundle: {bundle}",
            result.stderr,
        )
        self.assertNotIn("TEST FAILED", result.stderr)
        self.assertFalse(self.xcrun_log.exists(), "xcresulttool should not run")
        self.assertTrue(tmpdir.is_dir(), "a quiet-stopped run should keep its tmpdir")
        pid = int(self.pid_log.read_text().strip())
        self.assertEqual(int((tmpdir / "xcodebuild.pid").read_text().strip()), pid)
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)


if __name__ == "__main__":
    unittest.main()
