# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# task-vars: tag-push-inputs.sh passes plain NAME=value lines (a capital name, a value of A-Z a-z 0-9
# . _ / @ + , ~ - not starting with a dash, or empty, sixteen at most) and refuses the rest before the
# caller's code is fetched; tag-push-tasks.sh gives each task the variables as `task <name> NAME=value`,
# in verify as in make, and refuses a variable that is not plain even when the inputs step was skipped.
sha=0123456789abcdef0123456789abcdef01234567
inputs() { run go-lib/tag-push-inputs.sh TASKS=release DEFAULT_SOURCE=$sha "$@"; }
check() {
  inputs "TASK_VARS=PLUGIN=my-plugin_1/a@b+c,d~e.f
EMPTY=
X9_Y=v-1"
  want_exit 0
  inputs "TASK_VARS=$(printf 'V%d=1\n' $(seq 1 16))"
  want_exit 0
  inputs "TASK_VARS=$(printf 'V%d=1\n' $(seq 1 17))"
  want_exit 1
  want_says 'task-vars names more than 16 variables'
  for v in plugin=x 1A=x A-B=x NOEQUALS 'A=a b' 'A="x"' "A='x'" 'A=$x' 'A=`x`' 'A=x;y' A=-x A=--flag 'A=x\y' 'A=x|y' 'A=x&y' 'A=x(y)' 'A=x>y' 'A=*' 'A={x}' 'A=x=y' '=x'; do
    inputs "TASK_VARS=$v"
    want_exit 1
    want_says 'task-vars'
  done
  inputs 'TASK_VARS=A=1
B=2
A=3'
  want_exit 1
  want_says 'the task-vars name A is named twice'

  stub_cmd task 'printf "%s|" "$@" >>"$TASK_LOG"; echo >>"$TASK_LOG"'
  rm -f "$out_dir/tasks.log"
  run go-lib/tag-push-tasks.sh "TASK_LOG=$out_dir/tasks.log" 'TASKS=build
release' 'TASK_VARS=PLUGIN=p/q
EMPTY='
  want_exit 0
  [ "$(tr '\n' ' ' <"$out_dir/tasks.log")" = 'build|PLUGIN=p/q|EMPTY=| release|PLUGIN=p/q|EMPTY=| ' ] || fail "the task's arguments: '$(tr '\n' ' ' <"$out_dir/tasks.log")'"
  rm -f "$out_dir/tasks.log"
  run go-lib/tag-push-tasks.sh JOB=verify "TASK_LOG=$out_dir/tasks.log" TASKS=check
  want_exit 0
  [ "$(cat "$out_dir/tasks.log")" = 'check|' ] || fail "a task with no variables: '$(cat "$out_dir/tasks.log")'"
  run go-lib/tag-push-tasks.sh "TASK_LOG=$out_dir/tasks.log" TASKS=build 'TASK_VARS=PLUGIN=$(id)'
  want_exit 1
  want_says 'the task-vars value of PLUGIN is not plain'
  run go-lib/tag-push-tasks.sh JOB=push "TASK_LOG=$out_dir/tasks.log" TASKS=build
  want_exit 1
  want_says 'this script runs in make and verify, not in push'
}
break_file=go-lib/tag-push-lib.sh
break_from='[A-Za-z0-9._/@+,~][A-Za-z0-9._/@+,~-]*'
break_to='[A-Za-z0-9._/@+,~-][A-Za-z0-9._/@+,~-]*'
