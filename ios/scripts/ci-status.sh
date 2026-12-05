#!/usr/bin/env bash
# Shows the result of every CI job for the current commit, read from the GitHub API.
#   ios/scripts/ci-status.sh          one look
#   ios/scripts/ci-status.sh --wait   wait until every job has finished (60 minutes at most)
# Exits with 1 if a job failed, 3 if jobs are still running (without --wait), 4 if the API is unreachable.
set -euo pipefail

sha="$(git rev-parse HEAD)"
repository="$(git remote get-url origin | sed -E 's#\.git$##; s#^[^@/]+@[^:]+:#/#' | awk -F/ '{print $(NF-1)"/"$NF}')"

summary() {
    gh api "repos/${repository}/commits/${sha}/check-runs?per_page=100" --jq '
        [.check_runs[] | select(.name != "Dependabot")]
        | group_by(.name) | map(max_by(.id))
        | .[] | "\(.status)\t\(.conclusion // "-")\t\(.name)\t\(.id)"'
}

deadline=$(( $(date +%s) + 3600 ))
errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT

while true; do
    if [ "$(date +%s)" -ge "$deadline" ]; then
        echo "Still not finished after 60 minutes." >&2
        exit 3
    fi

    # A passing error of the GitHub API is not a failure of the CI: look again.
    if ! result="$(summary 2>"$errors")"; then
        # Authentication or unknown repository: waiting will not fix it.
        if grep -qE 'HTTP (401|403|404)' "$errors"; then
            cat "$errors" >&2
            exit 4
        fi
        [ "${1:-}" = "--wait" ] || { echo "GitHub API unreachable." >&2; exit 4; }
        sleep 30
        continue
    fi

    if [ -z "$result" ]; then
        state="pending"
    elif echo "$result" | grep -qv '^completed'; then
        state="running"
    elif echo "$result" | awk -F'\t' '$2 != "success" && $2 != "skipped" && $2 != "neutral"' | grep -q .; then
        state="failed"
    else
        state="success"
    fi

    if [ "${1:-}" != "--wait" ] || { [ "$state" != "pending" ] && [ "$state" != "running" ]; }; then
        break
    fi

    sleep 30
done

echo "Commit ${sha:0:7} on ${repository}: ${state}"
if [ -n "$result" ]; then
    echo "$result" | awk -F'\t' '{printf "  %-10s %-10s %s (job %s)\n", $1, $2, $3, $4}'
fi

case "$state" in
    success) exit 0 ;;
    failed) exit 1 ;;
    *) exit 3 ;;
esac
