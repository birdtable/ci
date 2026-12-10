# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check job runs its task once, by name; a red task is a red job that names the check, and a
# repository with no task runner is told so.
check() {
  stub_cmd task 'echo "task $* deadline=$CI_JOB_DEADLINE" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest" "CALLS=$work/calls"
  want_exit 0
  grep -qE '^task shards deadline=[0-9T:-]+Z$' "$work/calls" || fail "task: want shards with its deadline, got '$(cat "$work/calls")'"
  stub_cmd task 'exit 3'
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest"
  want_exit 1
  want_says 'extra-check shards ubuntu-latest: task shards failed'
}
break_file=go-lib/extra-check.sh
break_from='$cmd "$TASK" || bad'
break_to='$cmd "$TASK" || true || bad'
