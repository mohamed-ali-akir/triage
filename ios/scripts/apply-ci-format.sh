#!/usr/bin/env bash
# Applies the formatting diff printed by the CI job "iOS — cœur (Linux)" of the current commit,
# when its "Style (swift-format)" step failed. Without Swift on this machine, this is how the
# formatting of swift-format is applied.
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
diff_file="$(mktemp)"

"$root/ios/scripts/ci-logs.sh" "iOS — cœur" 100000 \
    | sed -E 's/\x1b\[[0-9;]*m//g' \
    | sed -n '/^diff -ru/,/^##\[error\]/p' \
    | grep -v '^##\[' > "$diff_file" || true

if [ ! -s "$diff_file" ]; then
    echo "No formatting diff in the log of the CI job for this commit."
    exit 1
fi

# The old file names (Sources/…, Tests/…, ../TriageApp/…) exist from ios/TriageKit: patch uses them.
cd "$root/ios/TriageKit"
patch -p0 --forward < "$diff_file"
echo "Formatting applied: check with git diff, then commit."
