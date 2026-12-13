#!/usr/bin/env bash
# content/task.sh: puts the task runner of an extra-check on PATH, from the repository's own tools.lock,
# the file setup-go-lib reads: one pin, not a second copy here. A content run has no Go, so only the
# line of a release binary serves, "task linux amd64 <sha256> <https url>", checked against its sha256
# before it is opened (actions/setup-go-lib/tools.sh does that). A line that builds task from source
# needs Go: it is ignored when a release-binary line for linux amd64 stands beside it (a repository may
# keep it for a place that has Go), and refused when none does.
#
# In (environment): LOCK (the repository's tools.lock), BIN (the folder the binary goes to, put on
# GITHUB_PATH), RUNNER_TEMP. Content runs on ubuntu-latest, linux amd64.
set -euo pipefail
: "${LOCK:?}" "${BIN:?}"
red() {
  echo "::error title=content::task.sh: $*"
  exit 1
}

[ -f "$LOCK" ] || red "no $LOCK: extra-checks needs the task runner pinned there, as 'task linux amd64 <sha256> <url>'"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tr -d '\r' <"$LOCK" | awk '$1 == "task"' >"$work/tools.lock"
[ -s "$work/tools.lock" ] || red "$LOCK has no task line: extra-checks needs 'task linux amd64 <sha256> <url>' there"
if awk '$2 == "linux" && $3 == "amd64" { found = 1 } END { exit !found }' "$work/tools.lock"; then
  # A release binary for this runner serves; a build line beside it is the repository's own, for a place with Go.
  awk '$2 != "build"' "$work/tools.lock" >"$work/tools.lock.bin" && mv "$work/tools.lock.bin" "$work/tools.lock"
elif awk '$2 == "build" { found = 1 } END { exit !found }' "$work/tools.lock"; then
  red "$LOCK builds task from source, which needs Go: pin a release binary, 'task linux amd64 <sha256> <url>'"
else
  red "$LOCK has no task line for linux amd64, the system content runs on"
fi

: "${GITHUB_PATH:=/dev/null}" "${GITHUB_ENV:=/dev/null}"
export GITHUB_PATH GITHUB_ENV
LOCK="$work/tools.lock" BIN="$BIN" BUILT="$work/built" TOOLS_GOOS=linux TOOLS_GOARCH=amd64 \
  bash "$(dirname "${BASH_SOURCE[0]}")/../actions/setup-go-lib/tools.sh"
[ -x "$BIN/task" ] || red "no $BIN/task after the lock was read"
