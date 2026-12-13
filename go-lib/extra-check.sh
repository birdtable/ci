#!/usr/bin/env bash
# One extra-check job's run: the repository's task, by its name in extra-checks. Its page:
# docs/go-lib.md, "extra-checks".
#
# In (environment): JOB (the job's name, for the messages), TASK (the task, which settings.sh checked
# is a name), RUN_FILE (a script of the repository, content.yml's run, in its place), MINUTES (the job's timeout-minutes), JOB_START (the epoch second the job started),
# CI_FULL and CI_TEST_TIMEOUT, which the task reads. CI_JOB_DEADLINE is exported for it. VERSION is
# the release proof's tag; the task sees it when it is set and not empty, and unset otherwise.
set -uo pipefail
[ -n "${VERSION:-}" ] || unset VERSION
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${JOB:=extra-check}" "${MINUTES:=15}"
CI_JOB_DEADLINE=$(rfc3339 $((${JOB_START:-$(date +%s)} + MINUTES * 60 - 120)))
export CI_JOB_DEADLINE
if [ -n "${RUN_FILE:-}" ]; then
  # A script of the repository: no arguments, and no shell of the entry's own (content.yml's run).
  echo "go-lib: $JOB: ./$RUN_FILE"
  "./$RUN_FILE" || bad "$JOB: $RUN_FILE failed: its output is above"
  exit "$failed"
fi
cmd=$(tool task '') ||
  red "$JOB: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod"
echo "go-lib: $JOB: $cmd $TASK"
# shellcheck disable=SC2086 # cmd is a command and its arguments
$cmd "$TASK" || bad "$JOB: task $TASK failed: its output is above"
exit "$failed"
