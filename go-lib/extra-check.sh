#!/usr/bin/env bash
# One extra-check job's run: the repository's task, by its name in extra-checks. Its page:
# docs/go-lib.md, "extra-checks".
#
# In (environment): JOB (the job's name, for the messages), TASK (the task, which settings.sh checked
# is a name), RUN_FILE (a script of the repository, content.yml's run, in its place), MINUTES (the timeout-minutes of the step that runs this),
# CI_FULL and CI_TEST_TIMEOUT, which the task reads. CI_JOB_DEADLINE is exported for it: two minutes short of
# MINUTES from now, the step's start, so a slow set-up before it takes nothing from the check. VERSION is
# the release proof's tag, and CI_INPUT_FILE the file of a content.yml entry's input-artifact; the task sees each when it is set and not empty, and unset otherwise.
set -uo pipefail
[ -n "${VERSION:-}" ] || unset VERSION
[ -n "${CI_INPUT_FILE:-}" ] || unset CI_INPUT_FILE
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${JOB:=extra-check}" "${MINUTES:=15}"
CI_JOB_DEADLINE=$(rfc3339 $(($(date +%s) + MINUTES * 60 - 120)))
export CI_JOB_DEADLINE
# A lint that reports only what a change adds (golangci-lint's new-from-rev, a commit) diffs against that commit.
# A shallow checkout, which the release proof takes, lacks it, and the lint then drops the diff and reports
# every older finding: the commit is fetched, at depth 1, or the job says it cannot be.
base=$(sed -n 's/^[[:space:]]*new-from-rev:[[:space:]]*\([0-9a-f]\{40\}\)\([^0-9a-f].*\)\{0,1\}$/\1/p' .golangci.yml .golangci.yaml 2>/dev/null | head -n 1)
if [ -n "$base" ] && ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  git fetch --quiet --depth=1 origin "$base" 2>/dev/null ||
    red "$JOB: the lint config's new-from-rev is $base, which this checkout lacks and cannot fetch from origin: the lint would report every finding from before it"
fi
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
