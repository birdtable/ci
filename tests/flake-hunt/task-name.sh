# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# task's name is checked as find-task's is: letters, digits and _ : . / -, not an option.
check() {
  local name
  for name in 'list; rm' --list 'a b'; do
    run go-lib/flake-hunt.sh "TASK=$name" COUNT=100
    want_exit 1
    want_says "go-flake-hunt: refused: task is not a task's name"
  done
}
# An option of the task runner is taken for a task's name.
break_file=go-lib/flake-hunt.sh
break_from='  [[ $TASK =~ ^[A-Za-z0-9_][A-Za-z0-9_:./-]*$ ]] || refuse'
break_to='  true || refuse'
