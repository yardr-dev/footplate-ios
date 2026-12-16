#!/usr/bin/env python3
"""Exercise scripts/sims-down with fake yardr, xcrun, flock and osascript."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parent / "sims-down"


STUB_YARDR = r'''#!/usr/bin/env python3
import os
import sys
print("ID                    BEAD                STAGE  GROUP")
for row in os.environ.get("TEST_SESSIONS", "").splitlines():
    print(row)
'''


STUB_XCRUN = r'''#!/usr/bin/env python3
import os
import sys
from pathlib import Path

log = Path(os.environ["TEST_XCRUN_LOG"])
with log.open("a") as output:
    output.write(" ".join(sys.argv[1:]) + "\n")
if sys.argv[1:3] == ["simctl", "list"]:
    print("== Devices ==")
    for udid in os.environ.get("TEST_BOOTED", "").splitlines():
        print(f"    iPhone ({udid}) (Booted)")
    sys.exit(0)
if sys.argv[1:3] == ["simctl", "shutdown"]:
    sys.exit(0)
sys.exit("unexpected xcrun arguments")
'''


STUB_FLOCK = r'''#!/usr/bin/env python3
import os
import sys

if os.environ.get("TEST_LOCK_HELD") == "1":
    sys.exit(1)
os.execvp(sys.argv[3], sys.argv[3:])
'''


STUB_PGREP = r'''#!/bin/sh
exit 1
'''


STUB_OSASCRIPT = r'''#!/usr/bin/env python3
from pathlib import Path
import os
print("quit")
'''


class SimsDownTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for name, text in [
            ("yardr", STUB_YARDR),
            ("xcrun", STUB_XCRUN),
            ("flock", STUB_FLOCK),
            ("pgrep", STUB_PGREP),
            ("osascript", STUB_OSASCRIPT),
            ("getconf", "#!/bin/sh\nprintf '%s' \"$TEST_TEMP_DIR\"\n"),
        ]:
            stub = self.bin / name
            stub.write_text(text)
            stub.chmod(0o755)
        self.xcrun_log = self.root / "xcrun.log"

    def run_sims_down(self, caller="footplate-ios-9kda", sessions="", booted="", lock_held=""):
        env = os.environ.copy()
        env.update({
            "PATH": str(self.bin) + os.pathsep + env["PATH"],
            "TEST_SESSIONS": sessions,
            "TEST_BOOTED": booted,
            "TEST_LOCK_HELD": lock_held,
            "TEST_TEMP_DIR": str(self.root) + "/",
            "TEST_XCRUN_LOG": str(self.xcrun_log),
        })
        return subprocess.run(
            [str(SCRIPT), caller],
            env=env,
            text=True,
            capture_output=True,
        )

    def test_another_footplate_session_running(self):
        result = self.run_sims_down(
            sessions="other footplate-ios-abcd running\n",
            booted="11111111-1111-1111-1111-111111111111",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("footplate-ios-abcd still running", result.stdout)
        self.assertFalse(self.xcrun_log.exists())

    def test_none_running_shuts_down_each_booted_udid(self):
        result = self.run_sims_down(
            booted="\n".join([
                "11111111-1111-1111-1111-111111111111",
                "22222222-2222-2222-2222-222222222222",
            ]),
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.xcrun_log.read_text()
        self.assertIn("simctl shutdown 11111111-1111-1111-1111-111111111111", calls)
        self.assertIn("simctl shutdown 22222222-2222-2222-2222-222222222222", calls)
        self.assertIn("sims-down: shut down 11111111-1111-1111-1111-111111111111", result.stdout)
        self.assertIn("sims-down: shut down 22222222-2222-2222-2222-222222222222", result.stdout)

    def test_lock_held_skips_and_says_so(self):
        result = self.run_sims_down(
            booted="11111111-1111-1111-1111-111111111111",
            lock_held="1",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("skipped 11111111-1111-1111-1111-111111111111: simulator lock held", result.stdout)

    def test_caller_own_bead_is_ignored(self):
        result = self.run_sims_down(
            sessions="back15 footplate-ios-9kda running\n",
            booted="11111111-1111-1111-1111-111111111111",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("sims-down: shut down", result.stdout)

    def test_no_yardr_on_path(self):
        env = os.environ.copy()
        empty_bin = self.root / "empty-bin"
        empty_bin.mkdir()
        env["PATH"] = str(empty_bin)
        result = subprocess.run(
            [str(SCRIPT), "footplate-ios-9kda"],
            env=env,
            text=True,
            capture_output=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("no yardr on PATH", result.stdout)


if __name__ == "__main__":
    unittest.main()
