#!/usr/bin/env python3
"""Exercise .yardr/ui-test and scripts/ui-test-report with fake xcodebuild,
xcrun, flock, yardr and mktemp: the names it takes, the edge it builds for, its
compute ticket, the appearance it leaves, the names that ran nothing and the
names its attachments come out under."""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / ".yardr" / "ui-test"
REPORT = ROOT / "scripts" / "ui-test-report"
# The gate's simulator and lock: the script must take the same ones, or a run
# takes no lock the gate sees.
GATE = (ROOT / ".yardr" / "test").read_text()
GATE_SIM = re.search(r"^sim=(\S+)$", GATE, re.M).group(1)
GATE_LOCK = re.search(r"^lock=.*$", GATE, re.M).group(0)

# What a stand-in logs of a call to the simulator: whether it was made under
# the lock, as every one must be.
NOTE = r'''
def note(what):
    if os.environ.get("TEST_LOCKED") != "1":
        what = "unlocked: " + what
    with Path(os.environ["TEST_SIM_LOG"]).open("a") as output:
        output.write(what + "\n")
'''

STUB_XCODEBUILD = r'''#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path
''' + NOTE + r'''
with Path(os.environ["TEST_ARGV_LOG"]).open("a") as output:
    output.write(json.dumps(sys.argv[1:]) + "\n")
note("xcodebuild")
with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
    output.write("xcodebuild\n")
if os.environ.get("TEST_NO_BUNDLE") != "1":
    Path(sys.argv[sys.argv.index("-resultBundlePath") + 1]).mkdir(parents=True)
sys.exit(int(os.environ.get("TEST_XCODEBUILD_EXIT", "0")))
'''

STUB_XCRUN = r'''#!/usr/bin/env python3
import json
import os
import sys
from pathlib import Path
''' + NOTE + r'''
args = sys.argv[1:]
if args[:1] == ["simctl"] and args[1] in ("shutdown", "bootstatus", "ui", "uninstall", "privacy"):
    note(" ".join(args))
    # A fresh simulator is down already and has no app to uninstall.
    sys.exit(149 if args[1] in ("shutdown", "uninstall") and os.environ.get("TEST_FRESH") == "1" else 0)
if args[:3] == ["xcresulttool", "export", "attachments"]:
    out = Path(args[args.index("--output-path") + 1])
    manifest = []
    for identifier, attachments in json.loads(os.environ.get("TEST_ATTACHMENTS", "{}")).items():
        entries = []
        for exported, suggested, timestamp in attachments:
            (out / exported).write_text(exported)
            entries.append({
                "exportedFileName": exported,
                "suggestedHumanReadableName": suggested,
                "timestamp": timestamp,
            })
        manifest.append({"testIdentifier": identifier, "attachments": entries})
    (out / "manifest.json").write_text(json.dumps(manifest))
    sys.exit(0)
if args[:4] == ["xcresulttool", "get", "test-results", "tests"]:
    if os.environ.get("TEST_RESULTS_UNREADABLE") == "1":
        sys.exit(1)
    suites = {}
    for identifier, result in json.loads(os.environ["TEST_CASES"]).items():
        suites.setdefault(identifier.split("/")[0], []).append(
            {"nodeType": "Test Case", "nodeIdentifier": identifier + "()", "result": result}
        )
    bundle = {
        "nodeType": "UI test bundle",
        "children": [{"nodeType": "Test Suite", "children": cases} for cases in suites.values()],
    }
    print(json.dumps({"testNodes": [{"nodeType": "Test Plan", "children": [bundle]}]}))
    sys.exit(0)
sys.exit("unexpected xcrun arguments: " + " ".join(args))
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
import json
import os
import sys
from pathlib import Path

if sys.argv[1:] == ["compute", "--help"]:
    if os.environ.get("TEST_YARDR_OLD") == "1":
        print("Usage:\n  yardr [command]")
    else:
        print("Usage:\n  yardr compute [flags] -- <command> [args...]")
    sys.exit(0)
if sys.argv[1:2] == ["compute"]:
    sep = sys.argv.index("--")
    Path(os.environ["TEST_YARDR_LOG"]).write_text(json.dumps(sys.argv[1:sep + 1]))
    with Path(os.environ["TEST_ORDER_LOG"]).open("a") as output:
        output.write("ticket\n")
    os.execvp(sys.argv[sep + 1], sys.argv[sep + 1:])
sys.exit("unexpected yardr arguments: " + " ".join(sys.argv[1:]))
'''

# The script's temp dirs, inside the test's own: it keeps them for the person
# who ran it, and macOS's mktemp takes no TMPDIR.
STUB_MKTEMP = r'''#!/usr/bin/env python3
import os
import sys
import tempfile

if sys.argv[1:] != ["-d"]:
    sys.exit("unexpected mktemp arguments")
print(tempfile.mkdtemp(dir=os.environ["TEST_TMP"]))
'''

CASES = {"AAPairForHand/testPairForHand": "Passed", "LineScreenTests/testTheBoard": "Passed"}
MARK = "_0_1BC85D5F-0BFD-4658-B8A1-255396D4FE5F"


class UITestScriptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"
        (self.repo / ".yardr").mkdir(parents=True)
        (self.repo / "scripts").mkdir()
        shutil.copy2(SCRIPT, self.repo / ".yardr" / "ui-test")
        shutil.copy2(REPORT, self.repo / "scripts" / "ui-test-report")
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for name, text in [
            ("xcodebuild", STUB_XCODEBUILD),
            ("xcrun", STUB_XCRUN),
            ("flock", STUB_FLOCK),
            ("yardr", STUB_YARDR),
            ("mktemp", STUB_MKTEMP),
        ]:
            stub = self.bin / name
            stub.write_text(text)
            stub.chmod(0o755)
        (self.root / "tmp").mkdir()
        self.argv_log = self.root / "xcodebuild-argv"
        self.sim_log = self.root / "sim-calls"
        self.yardr_log = self.root / "yardr-argv"
        # The lock, the tickets and xcodebuild, in the order they came.
        self.order_log = self.root / "order"

    def run_script(self, *names, cases=CASES, attachments=None, **extra_env):
        for log in (self.argv_log, self.sim_log, self.yardr_log, self.order_log):
            log.unlink(missing_ok=True)
        env = {key: value for key, value in os.environ.items() if key != "EDGE_URL"}
        env.update(
            {
                "PATH": str(self.bin) + os.pathsep + env["PATH"],
                "TEST_ARGV_LOG": str(self.argv_log),
                "TEST_SIM_LOG": str(self.sim_log),
                "TEST_YARDR_LOG": str(self.yardr_log),
                "TEST_ORDER_LOG": str(self.order_log),
                "TEST_TMP": str(self.root / "tmp"),
                "TEST_CASES": json.dumps(cases),
                "TEST_ATTACHMENTS": json.dumps(attachments or {}),
            }
        )
        env.update(extra_env)
        return subprocess.run(
            ["sh", ".yardr/ui-test", *names],
            cwd=self.repo,
            env=env,
            text=True,
            capture_output=True,
        )

    def builds(self):
        """The arguments of each xcodebuild run."""
        if not self.argv_log.exists():
            return []
        return [json.loads(line) for line in self.argv_log.read_text().splitlines()]

    def sim_calls(self):
        return self.sim_log.read_text().splitlines() if self.sim_log.exists() else []

    def shots(self, result):
        lines = [line for line in result.stdout.splitlines() if line.startswith("attachments: ")]
        self.assertEqual(len(lines), 1, result.stdout + result.stderr)
        return Path(lines[0].removeprefix("attachments: "))

    def test_no_name_is_refused(self):
        # An empty name would leave -only-testing naming the whole bundle.
        for names in [(), ("",), ("LineScreenTests", "")]:
            with self.subTest(names=names):
                result = self.run_script(*names)

                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("usage: .yardr/ui-test", result.stderr)
                self.assertEqual(self.builds(), [], "xcodebuild should not run")
                self.assertEqual(self.sim_calls(), [], "the simulator should not be touched")

    def test_two_names_run_in_one_xcodebuild_with_the_simulator_dark_around_it(self):
        result = self.run_script("AAPairForHand", "LineScreenTests/testTheBoard", TEST_FRESH="1")

        self.assertEqual(result.returncode, 0, result.stderr)
        [argv] = self.builds()
        self.assertEqual(
            [arg for arg in argv if arg.startswith("-only-testing")],
            [
                "-only-testing:FootplateUITests/AAPairForHand",
                "-only-testing:FootplateUITests/LineScreenTests/testTheBoard",
            ],
        )
        self.assertIn(f"platform=iOS Simulator,id={GATE_SIM}", argv)
        self.assertEqual(
            self.sim_calls(),
            [
                f"simctl shutdown {GATE_SIM}",
                f"simctl bootstatus {GATE_SIM} -b",
                f"simctl ui {GATE_SIM} appearance dark",
                f"simctl uninstall {GATE_SIM} dev.yardr.footplate",
                f"simctl privacy {GATE_SIM} reset all dev.yardr.footplate",
                "xcodebuild",
                f"simctl ui {GATE_SIM} appearance dark",
            ],
        )
        self.assertIn(GATE_LOCK, SCRIPT.read_text().splitlines())

    def test_a_name_that_ran_nothing_fails_and_is_named(self):
        cases = {**CASES, "ChatScreenTests/testA": "Skipped", "PairScreenTests/testA": "Failed"}
        for names, empty in [
            # Beside one that ran, which is all xcodebuild's own output shows.
            (("AAPairForHand", "NoSuchTests"), ["NoSuchTests"]),
            # A suite whose tests all skipped ran none.
            (("ChatScreenTests", "AAPairForHand"), ["ChatScreenTests"]),
            # A test the suite does not have, and the start of one it has.
            (("AAPairForHand/testPair",), ["AAPairForHand/testPair"]),
            (("LineScreen", "LineScreenTests/testNope"), ["LineScreen", "LineScreenTests/testNope"]),
            (("AAPairForHand/testPairForHand()", "PairScreenTests"), []),
        ]:
            with self.subTest(names=names):
                result = self.run_script(*names, cases=cases)

                self.assertEqual(result.returncode, 1 if empty else 0, result.stderr)
                named = [line.split(": no tests ran")[0] for line in result.stderr.splitlines()]
                self.assertEqual(named, empty, result.stderr)

        with self.subTest("a bundle that cannot be read is no pass"):
            result = self.run_script("AAPairForHand", TEST_RESULTS_UNREADABLE="1")

            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn("cannot read which tests ran", result.stderr)

    def test_edge_url_reaches_the_build_and_names_the_app_it_replaces(self):
        # The two ids are Config/Edge.xcconfig's, so a renamed build fails here.
        config = (ROOT / "Config" / "Edge.xcconfig").read_text()
        self.assertIn("EDGE_ID_https___my_yardr_dev = dev.yardr.footplate\n", config)
        self.assertIn("default=dev.yardr.footplate.edge)", config)

        for edge, app in [
            (None, "dev.yardr.footplate"),
            ("", "dev.yardr.footplate"),
            ("http://127.0.0.1:51234", "dev.yardr.footplate.edge"),
            ("https://my.yardr.dev", "dev.yardr.footplate"),
        ]:
            with self.subTest(edge=edge):
                extra = {} if edge is None else {"EDGE_URL": edge}

                result = self.run_script("AAPairForHand", **extra)

                self.assertEqual(result.returncode, 0, result.stderr)
                [argv] = self.builds()
                self.assertEqual(
                    [arg for arg in argv if arg.startswith("EDGE_URL")],
                    [f"EDGE_URL={edge}"] if edge else [],
                )
                self.assertEqual(
                    [call.split()[-1] for call in self.sim_calls() if " uninstall " in call or " privacy " in call],
                    [app, app],
                )

    def test_takes_a_compute_ticket_before_the_lock(self):
        # A run that queues for its ticket with the lock held deadlocks with a
        # landing, which waits for the lock with its ticket held.
        result = self.run_script("AAPairForHand")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            json.loads(self.yardr_log.read_text()), ["compute", "--why", "footplate-ios-ui-test", "--"]
        )
        self.assertEqual(
            self.order_log.read_text().splitlines(), ["wait", "ticket", "lock", "xcodebuild"]
        )
        self.assertIn("xcodebuild", self.sim_calls(), "xcodebuild should run under the lock")

    def test_a_simulator_taken_while_queueing_gives_the_ticket_back(self):
        # The status that comes through is xcodebuild's, not flock's own 97.
        result = self.run_script("AAPairForHand", TEST_LOCK_TAKEN="1", TEST_XCODEBUILD_EXIT="65")

        self.assertEqual(result.returncode, 65, result.stderr)
        self.assertEqual(
            self.order_log.read_text().splitlines(),
            ["wait", "ticket", "taken", "wait", "ticket", "lock", "xcodebuild"],
        )
        self.assertIn("the simulator was taken while this run waited for its ticket", result.stderr)

    def test_runs_without_a_ticket_when_yardr_is_absent_or_older(self):
        def runs_unticketed(**extra_env):
            result = self.run_script("AAPairForHand", **extra_env)

            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("yardr compute unavailable, running without a ticket", result.stderr)
            self.assertEqual(len(self.builds()), 1)
            self.assertFalse(self.yardr_log.exists(), "yardr compute should not run")

        with self.subTest(case="older"):
            runs_unticketed(TEST_YARDR_OLD="1")

        # Absent: drop the stub and any PATH directory holding a real yardr,
        # keeping python3 reachable for the stubs.
        with self.subTest(case="absent"):
            (self.bin / "yardr").unlink()
            path = os.pathsep.join(
                [str(self.bin)]
                + [
                    d
                    for d in os.environ["PATH"].split(os.pathsep)
                    if d and not (Path(d) / "yardr").is_file()
                ]
            )
            if shutil.which("python3", path=path) is None:
                (self.bin / "python3").symlink_to(sys.executable)
            runs_unticketed(PATH=path)

    def test_a_failing_run_keeps_its_status_and_leaves_the_simulator_dark(self):
        attachments = {"LineScreenTests/testTheBoard()": [["A.png", f"Board{MARK}.png", 1.0]]}

        for no_bundle in ("0", "1"):
            with self.subTest(no_bundle=no_bundle):
                result = self.run_script(
                    "LineScreenTests",
                    attachments=attachments,
                    TEST_XCODEBUILD_EXIT="65",
                    TEST_NO_BUNDLE=no_bundle,
                )

                self.assertEqual(result.returncode, 65, result.stderr)
                self.assertEqual(self.sim_calls()[-2:], ["xcodebuild", f"simctl ui {GATE_SIM} appearance dark"])
                if no_bundle == "1":
                    self.assertNotIn("attachments:", result.stdout)
                    continue
                # A failure's screenshots are what the run is for.
                self.assertTrue((self.shots(result) / "LineScreenTests-testTheBoard-Board.png").is_file())

    def test_attachments_come_out_under_their_names(self):
        # Each row: the file as exported, the name Xcode suggests for it, when
        # it was taken, and the name it comes out under.
        rows = {
            "AAPairForHand/testPairForHand()": [
                # One name twice, listed in the order they were not taken in,
                # and once more in other capitals, which is one file on APFS.
                ("B.png", f"Paired chat{MARK}.png", 20.0, "AAPairForHand-testPairForHand-Paired chat-2.png"),
                ("A.png", f"Paired chat{MARK}.png", 10.0, "AAPairForHand-testPairForHand-Paired chat.png"),
                ("C.png", f"paired chat{MARK}.png", 30.0, "AAPairForHand-testPairForHand-paired chat-3.png"),
            ],
            "YardDrawerTests/testTheDrawer()": [
                # The same name in another test is another file, unnumbered.
                ("D.png", f"Paired chat{MARK}.png", 5.0, "YardDrawerTests-testTheDrawer-Paired chat.png"),
                # What XCTest attaches itself: the exported file says the kind,
                # where the suggested name's last dot may not.
                ("E.txt", f"App UI hierarchy for dev.yardr{MARK}.footplate", 6.0,
                 "YardDrawerTests-testTheDrawer-App UI hierarchy for dev.yardr.footplate.txt"),
                ("F", "UI Snapshot 2026-12-22 at 10.38.27 AM", 7.0,
                 "YardDrawerTests-testTheDrawer-UI Snapshot 2026-12-22 at 10.38.27 AM"),
                ("G.mp4", "Screen Recording 2026-12-22 at 10.38.16 AM.mp4", 8.0,
                 "YardDrawerTests-testTheDrawer-Screen Recording 2026-12-22 at 10.38.16 AM.mp4"),
                # A file name and nothing else.
                ("H.png", f"Drawer, Shell cards: tapped{MARK}.png", 9.0,
                 "YardDrawerTests-testTheDrawer-Drawer, Shell cards_ tapped.png"),
                ("I.png", f"../../up/out{MARK}.png", 10.0, "YardDrawerTests-testTheDrawer-.._.._up_out.png"),
                ("J.png", "x" * 300 + f"{MARK}.png", 11.0, None),
            ],
        }

        result = self.run_script(
            "AAPairForHand",
            attachments={test: [row[:3] for row in files] for test, files in rows.items()},
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        shots = self.shots(result)
        manifest = json.loads((shots / "manifest.json").read_text())
        names = []
        for test in manifest:
            for entry, (exported, suggested, _, wanted) in zip(test["attachments"], rows[test["testIdentifier"]]):
                name = entry["exportedFileName"]
                names.append(name)
                if wanted is None:
                    # Cut to fit, and still its own kind.
                    self.assertLessEqual(len(name.encode()), 255)
                    self.assertTrue(name.startswith("YardDrawerTests-testTheDrawer-xxx"), name)
                    self.assertTrue(name.endswith(".png"), name)
                else:
                    self.assertEqual(name, wanted)
                # The manifest names the file that holds what was exported as that.
                self.assertEqual((shots / name).read_text(), exported)
                self.assertEqual(entry["suggestedHumanReadableName"], suggested)
        self.assertEqual(sorted(path.name for path in shots.iterdir()), sorted([*names, "manifest.json"]))


if __name__ == "__main__":
    unittest.main()
