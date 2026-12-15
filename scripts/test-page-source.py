#!/usr/bin/env python3
"""Keep kept pages free of JavaScript bridges and evaluation APIs."""

import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Footplate"
FORBIDDEN = [
    ("WKUserContentController.add(_:name:)", re.compile(r"\.add\s*\([^)]*\bname\s*:")),
    ("addScriptMessageHandler", re.compile(r"\baddScriptMessageHandler\s*\(")),
    ("addUserScript", re.compile(r"\baddUserScript\s*\(")),
    ("evaluateJavaScript", re.compile(r"\bevaluateJavaScript\s*\(")),
]


def main() -> int:
    files = sorted(SOURCE.rglob("*.swift"))
    if not files:
        print(f"no Swift production sources under {SOURCE}", file=sys.stderr)
        return 1

    findings = []
    for path in files:
        source = path.read_text(encoding="utf-8")
        for label, pattern in FORBIDDEN:
            for match in pattern.finditer(source):
                line = source.count("\n", 0, match.start()) + 1
                findings.append(f"{path.relative_to(ROOT)}:{line}: {label}")

    if findings:
        print("forbidden page JavaScript API in production source:", file=sys.stderr)
        print("\n".join(findings), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
