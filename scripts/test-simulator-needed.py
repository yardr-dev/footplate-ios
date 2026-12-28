#!/usr/bin/env python3
"""Exercise scripts/simulator-needed in a throwaway repository whose origin/main
is its first commit, with a change of each kind on top of it."""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parent / "simulator-needed"

# Tracked in the first commit.
BASE = [
    ".yardr/depot.md",
    ".yardr/flows/default/new.md",
    ".yardr/test",
    ".yardr/ui-test",
    "AGENTS.md",
    "ChannelBinding/README.md",
    "Footplate.xcodeproj/project.pbxproj",
    "Footplate/App/A.swift",
    "README.md",
    "docs/appstore/description.txt",
    "docs/design/note.md",
]

# Each form of path that may be left out: a tracked file and a new one.
LEFT_OUT = [
    ("docs/design/note.md", "docs/design/new.md"),
    ("docs/appstore/description.txt", "docs/appstore/new.png"),
    (".yardr/depot.md", ".yardr/new.md"),
    (".yardr/flows/default/new.md", ".yardr/flows/type/new.flow"),
    ("README.md", "NEW.md"),
]

# Each of these runs the simulator, alone: tracked, or new and listed nowhere.
NEEDED = [
    "Footplate/App/A.swift",
    "Footplate/App/New.swift",
    "Footplate.xcodeproj/project.pbxproj",
    ".yardr/test",
    ".yardr/ui-test",
    "new-file",
    "ChannelBinding/README.md",
    "scripts/simulator-needed",
]


class SimulatorNeededTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        # A yard session's git points at the yard's hooks, a hook's at its own
        # repository, and a landing's YARDR_LANDING would answer every case.
        self.env = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith("GIT_") and key != "YARDR_LANDING"
        }
        self.env.update(
            GIT_CONFIG_GLOBAL=os.devnull,
            GIT_CONFIG_NOSYSTEM="1",
            GIT_AUTHOR_NAME="t",
            GIT_AUTHOR_EMAIL="t@t",
            GIT_COMMITTER_NAME="t",
            GIT_COMMITTER_EMAIL="t@t",
        )
        self.git("init", "-q")
        self.change(*BASE)
        (self.repo / "scripts").mkdir()
        shutil.copy2(SCRIPT, self.repo / "scripts" / SCRIPT.name)
        self.commit()
        self.git("update-ref", "refs/remotes/origin/main", "HEAD")
        self.base = self.git("rev-parse", "--short", "HEAD")

    def git(self, *args):
        return subprocess.run(
            ["git", *args], cwd=self.repo, env=self.env, check=True, text=True, capture_output=True
        ).stdout.strip()

    def change(self, *names):
        """Add a line to each file named, making it where it is new."""
        for name in names:
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open("a") as output:
                output.write("change\n")

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "change")

    def reset(self):
        self.git("reset", "-q", "--hard", "origin/main")
        self.git("clean", "-qfdx")

    def answer(self, **extra_env):
        result = subprocess.run(
            ["sh", "scripts/simulator-needed"],
            cwd=self.repo,
            env={**self.env, **extra_env},
            text=True,
            capture_output=True,
        )
        return result.returncode, result.stdout

    def assert_left_out(self):
        self.assertEqual(self.answer(), (1, self.base + "\n"))

    def assert_needed(self, **extra_env):
        self.assertEqual(self.answer(**extra_env), (0, ""))

    def test_a_document_or_a_yard_file_may_be_left_out(self):
        for tracked, new in LEFT_OUT:
            for state, name in [("committed", tracked), ("uncommitted", tracked), ("untracked", new)]:
                with self.subTest(name=name, state=state):
                    self.reset()
                    self.change(name)
                    if state == "committed":
                        self.commit()
                    self.assert_left_out()

    def test_any_other_path_runs_the_simulator(self):
        for name in NEEDED:
            for committed in (False, True):
                with self.subTest(name=name, committed=committed):
                    self.reset()
                    self.change(name)
                    if committed:
                        self.commit()
                    self.assert_needed()

    def test_code_beside_a_document_runs_the_simulator(self):
        self.change("docs/design/note.md", "Footplate/App/A.swift", "README.md")
        self.assert_needed()
        self.reset()
        self.change("Footplate/App/A.swift")
        self.commit()
        self.change("docs/design/note.md")
        self.assert_needed()

    def test_a_swift_file_moved_into_docs_runs_the_simulator(self):
        self.git("mv", "Footplate/App/A.swift", "docs/A.swift")
        self.assert_needed()
        self.commit()
        self.assert_needed()

    def test_a_deleted_file_counts_by_its_path(self):
        self.git("rm", "-q", "docs/design/note.md")
        self.assert_left_out()
        self.git("rm", "-q", "Footplate/App/A.swift")
        self.assert_needed()

    def test_a_name_is_read_whole(self):
        # A name with a space is not two paths, and one that is a glob of a
        # document is not that document.
        self.change("docs/a b.txt")
        self.assert_left_out()
        self.reset()
        self.change("README.m[d]")
        self.assert_needed()

    def test_what_cannot_be_left_out_runs_the_simulator(self):
        # No change at all.
        self.assert_needed()
        # From here a document stands ready to be left out, committed and not, so
        # that only the thing named keeps the simulator.
        self.change("docs/design/note.md")
        self.commit()
        self.change("docs/new.md")
        self.assert_left_out()
        self.assert_needed(YARDR_LANDING="1")
        stub = self.root / "bin" / "git"
        stub.parent.mkdir()
        stub.write_text(
            '#!/bin/sh\n[ "$1" != "$GIT_FAILS" ] || exit 128\n'
            f'exec "{shutil.which("git", path=self.env["PATH"])}" "$@"\n'
        )
        stub.chmod(0o755)
        path = str(stub.parent) + os.pathsep + self.env["PATH"]
        for call in ("merge-base", "diff", "ls-files", "rev-parse"):
            with self.subTest(failing=call):
                self.assert_needed(PATH=path, GIT_FAILS=call)
        # No origin/main to compare with.
        self.git("update-ref", "-d", "refs/remotes/origin/main")
        self.assert_needed()


if __name__ == "__main__":
    unittest.main()
