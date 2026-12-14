#!/usr/bin/env bash
# content/runner.sh: content.yml's runner and max-jobs settings, refused in changes before a matrix reads
# them. runner is one runs-on label, the Linux runner of every job (docs/content.md, "Runner and legs at
# once"); max-jobs is a whole number of legs at once from 0 (no cap) to 256, a matrix's most. changes runs
# on runner itself, so in a call a label no runner carries leaves the run queued and this never sees it:
# the runner check holds for a run of this script on its own, and keeps a bad value out of the log line.
#
# In (environment): RUNNER, MAX_JOBS. Red on a setting it refuses, naming it.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

[[ ${RUNNER:-ubuntu-latest} =~ ^[A-Za-z0-9._-]+$ ]] ||
  red "content: refused: runner is '${RUNNER:-}', which is not a runs-on label"
[[ ${MAX_JOBS:-0} =~ ^[0-9]+$ ]] && [ "${MAX_JOBS:-0}" -le 256 ] ||
  red "content: refused: max-jobs is '${MAX_JOBS:-}', which is not a whole number from 0 to 256"
echo "content: runner ${RUNNER:-ubuntu-latest}, max-jobs ${MAX_JOBS:-0}"
