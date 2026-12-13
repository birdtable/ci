# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push-tasks.sh: each task runs by the runner on PATH, in the order given; a task that fails ends
# the step red, naming it, and the tasks after it do not run.
check() {
  stub_cmd task 'echo "$1" >>"$TASK_LOG"; [ "$1" != broken ]'
  rm -f "$out_dir/tasks.log"
  run go-lib/tag-push-tasks.sh "TASK_LOG=$out_dir/tasks.log" 'TASKS=build
release

go-analyzers-tag'
  want_exit 0
  [ "$(tr '\n' ' ' <"$out_dir/tasks.log")" = 'build release go-analyzers-tag ' ] || fail "the order: '$(tr '\n' ' ' <"$out_dir/tasks.log")'"

  rm -f "$out_dir/tasks.log"
  run go-lib/tag-push-tasks.sh "TASK_LOG=$out_dir/tasks.log" 'TASKS=build
broken
release'
  want_exit 1
  want_says 'task broken failed'
  [ "$(tr '\n' ' ' <"$out_dir/tasks.log")" = 'build broken ' ] || fail "a task ran after the red one: '$(tr '\n' ' ' <"$out_dir/tasks.log")'"
}
break_file=go-lib/tag-push-tasks.sh
break_from='|| refuse "task $t failed: its output is above"'
break_to='|| true'
