# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# modules with task: a task runs once, from the repository's root, so any list but ["."] is refused.
check() {
  local modules
  for modules in '["tools/gate"]' '[".", "tools/gate"]' '[]' 'not json'; do
    run go-lib/flake-hunt.sh TASK=list COUNT=100 "MODULES=$modules"
    want_exit 1
    want_says "go-flake-hunt: refused: modules is $modules with task"
  done
  run go-lib/flake-hunt.sh TASK=list COUNT=100 'MODULES=[ "." ]'
  want_exit 0
  # With a pattern the plan does not read modules, as before: test.sh does.
  run go-lib/flake-hunt.sh 'TEST=^TestA$' 'MODULES=["tools/gate"]'
  want_exit 0
}
# The second module's tests are never run, and the hunt is green.
break_file=go-lib/flake-hunt.sh
break_from='  [ "$(jq -c . <<<"$modules" 2>/dev/null)" = '\''["."]'\'' ] || refuse'
break_to='  true || refuse'
