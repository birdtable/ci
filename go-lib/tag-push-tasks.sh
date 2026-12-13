#!/usr/bin/env bash
# tag-push-tasks: the caller's tasks, in order, each by the pinned task runner on PATH. No token is in
# this step's environment. Its page: docs/tag-push.md.
#
# In (environment): TASKS, one task name a line (tag-push-inputs.sh checked them).
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB='make'

command -v task >/dev/null 2>&1 || refuse "no task runner on PATH: pin it in tools.lock"
while IFS= read -r t; do
  [[ $t =~ ^[A-Za-z0-9][A-Za-z0-9:._-]*$ ]] || refuse "the task '$t' is not a task name"
  echo "tag-push: task $t"
  task "$t" || refuse "task $t failed: its output is above"
done < <(lines "${TASKS:-}")
