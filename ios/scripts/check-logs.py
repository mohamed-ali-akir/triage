#!/usr/bin/env python3
"""Checks that the iOS code logs nothing in clear.

- print, debugPrint, dump, NSLog and os_log are forbidden in the sources (not in the tests): their
  output goes to the logs of the device without any stated privacy. Logger is the only way.
- Every value interpolated in a message given to a logging method (debug, info, error…, whatever
  the name of the Logger) states its privacy (.public or .private): the default hides it, but
  saying it makes the choice visible in review.

    python3 ios/scripts/check-logs.py
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = [ROOT / "TriageApp", ROOT / "TriageKit" / "Sources"]

FORBIDDEN = re.compile(r'(?<![\w.])(print|debugPrint|dump|NSLog|os_log)\(')
LOG_CALL = re.compile(r'\.(?:debug|info|notice|error|warning|fault|critical|trace|log)\(\s*"((?:[^"\\]|\\.)*)"', re.S)
INTERPOLATION = re.compile(r'\\\(((?:[^()]|\([^()]*\))*)\)')


def main():
    problems = []
    for folder in SOURCES:
        for path in sorted(folder.rglob("*.swift")):
            text = path.read_text(encoding="utf-8")
            name = path.relative_to(ROOT)
            for number, line in enumerate(text.splitlines(), start=1):
                if not line.lstrip().startswith("//") and FORBIDDEN.search(line):
                    problems.append(f"{name}:{number}: {FORBIDDEN.search(line).group(1)} is forbidden, use OSLog")
            for call in LOG_CALL.finditer(text):
                for value in INTERPOLATION.findall(call.group(1)):
                    if "privacy:" not in value:
                        number = text.count("\n", 0, call.start()) + 1
                        problems.append(f"{name}:{number}: \\({value}) states no privacy")

    for problem in problems:
        print(problem)

    if problems:
        return 1

    print("Logs: no print, and every logged value states its privacy.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
