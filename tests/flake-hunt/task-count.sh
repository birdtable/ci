# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# count with task: a task runs once in each job, so a count of the caller's own is refused. The
# workflow's default, 100, passes, as does a caller that writes 100. An empty count is 1, as for a pattern.
check() {
  local count
  for count in 1 200 ''; do
    run go-lib/flake-hunt.sh TASK=list "COUNT=$count"
    want_exit 1
    want_says "go-flake-hunt: refused: count is ${count:-1} with task"
  done
  run go-lib/flake-hunt.sh TASK=list COUNT=100
  want_exit 0
}
# The caller asked for 200 runs, and one ran.
break_file=go-lib/flake-hunt.sh
break_from='  [ "$count" = 100 ] || refuse'
break_to='  true || refuse'
