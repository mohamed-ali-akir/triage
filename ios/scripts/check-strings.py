#!/usr/bin/env python3
"""Checks that every interface string of the iOS application is in its string catalogue.

The views write their French sentences as keys of Localizable.xcstrings. This script finds the
string literals given to SwiftUI views (Text, Label, Button…), and fails when one is missing from
the catalogue, or when the catalogue keeps a key that no view uses any more.

    python3 ios/scripts/check-strings.py           # check
    python3 ios/scripts/check-strings.py --write   # rewrite the catalogue from the views
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "TriageApp"
CATALOGUE = SOURCES / "Resources" / "Localizable.xcstrings"

# A literal given as first argument to one of these is a localised key (LocalizedStringKey).
VIEWS = (
    "Text|Label|Button|TextField|SecureField|Toggle|Section|LabeledContent|ProgressView"
    "|ContentUnavailableView|Picker|Menu|Link|navigationTitle|alert|confirmationDialog"
    "|accessibilityLabel|accessibilityHint|accessibilityValue"
)
LOCALISED = re.compile(
    r'\b(?:(?:' + VIEWS + r')\(|String\(localized:|prompt:)\s*"((?:[^"\\]|\\.)*)"'
)
INTERPOLATION = re.compile(r'\\\((?:[^()]|\([^()]*\))*\)')


def keys_in_views():
    keys = {}
    for path in sorted(SOURCES.rglob("*.swift")):
        for match in LOCALISED.finditer(path.read_text(encoding="utf-8")):
            # An interpolated string is looked up with a format specifier (strings only here).
            key = INTERPOLATION.sub("%@", match.group(1))
            keys.setdefault(key, path.relative_to(ROOT))
    return keys


def main():
    used = keys_in_views()

    if "--write" in sys.argv:
        catalogue = {
            "sourceLanguage": "fr",
            "strings": {key: {"extractionState": "manual"} for key in sorted(used)},
            "version": "1.0",
        }
        CATALOGUE.parent.mkdir(parents=True, exist_ok=True)
        CATALOGUE.write_text(json.dumps(catalogue, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"{CATALOGUE.relative_to(ROOT)}: {len(used)} strings")
        return 0

    catalogue = json.loads(CATALOGUE.read_text(encoding="utf-8"))
    known = set(catalogue["strings"])
    missing = sorted(set(used) - known)
    unused = sorted(known - set(used))

    for key in missing:
        print(f"Missing from the catalogue: {key!r} ({used[key]})")
    for key in unused:
        print(f"Used by no view: {key!r}")

    if missing or unused:
        print("Fix the views, or run: python3 ios/scripts/check-strings.py --write")
        return 1

    print(f"Strings: the {len(used)} strings of the interface are in the catalogue.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
