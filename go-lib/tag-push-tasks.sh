#!/usr/bin/env bash
# tag-push-tasks: the caller's tasks, in order, each by the pinned task runner on PATH, each given the
# task-vars as `task <name> NAME=value`. No token is in this step's environment. Runs in make (tasks)
# and in verify (verify-tasks, after the tags are pushed). Its page: docs/tag-push.md.
#
# In (environment): TASKS, one task name a line; TASK_VARS, none or lines NAME=value; JOB (make when
# unset; verify in the verify job), and CI_INPUT_FILE, input-artifact's file, which the tasks read. tag-push-inputs.sh checked them, and they are checked again here.
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB=${JOB:-make}
case $JOB in make | verify) ;; *) refuse "this script runs in make and verify, not in $JOB" ;; esac

# The file of input-artifact: unset for the tasks of a call that names none, and of verify.
[ -n "${CI_INPUT_FILE:-}" ] || unset CI_INPUT_FILE
command -v task >/dev/null 2>&1 || refuse "no task runner on PATH: pin it in tools.lock"
check_task_names tasks "${TASKS:-}"
check_task_vars "${TASK_VARS:-}"
vars=()
while IFS= read -r v; do vars+=("$v"); done < <(lines "${TASK_VARS:-}")
while IFS= read -r t; do
  echo "tag-push: task $t${vars[*]:+ ${vars[*]}}"
  task "$t" ${vars[@]+"${vars[@]}"} || refuse "task $t failed: its output is above"
done < <(lines "${TASKS:-}")
