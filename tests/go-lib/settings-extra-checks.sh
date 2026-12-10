# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# extra-checks takes task names, and a system an entry names is one of checks-os; anything else is
# refused before a job runs.
refused() { # $1 the setting, $2 the message, $3... other settings
  run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=$1" "${@:3}"
  want_exit 1
  want_says "go-lib: refused: $2"
}
check() {
  local shape='extra-checks is not a JSON list of task names and {"task": name, "timeout": duration, "systems": [runner]} objects'
  local long='extra-checks holds a timeout that is not a Go duration of h, m and s above zero, such as 5m'
  run go-lib/settings.sh 'MODULES=["."]' 'EXTRA_CHECKS=[{"task":"a"},{"task":"b","timeout":"1h30m"}]'
  want_exit 0
  refused '[{"task":"a","timeout":"5"}]' "$long"
  refused '[{"task":"a","timeout":"0m"}]' "$long"
  refused '[{"task":"a","timeout":5}]' "$shape"
  local name="extra-checks holds an entry that is not a task's name"
  refused '["a",{"task":"b","systems":["windows-latest"]}]' 'extra-checks names a system that checks-os does not list'
  run go-lib/settings.sh 'MODULES=["."]' 'EXTRA_CHECKS=["a:b",{"task":"b","systems":["windows-latest"]}]' \
    'CHECKS_OS=["ubuntu-latest","windows-latest"]'
  want_exit 0
  refused 'a' "$shape"
  refused '{"a":["ubuntu-latest"]}' "$shape"
  refused '[1]' "$shape"
  refused '[{"systems":["ubuntu-latest"]}]' "$shape"
  refused '[{"task":"a","systems":[]}]' "$shape"
  refused '[{"task":"a","systems":["ubuntu-latest"],"env":"X=1"}]' "$shape"
  refused '["--version"]' "$name"
  refused '["a b"]' "$name"
  refused '["A=1"]' "$name"
  refused '["a\nb"]' "$name"
  refused '["a","a"]' 'extra-checks names a task twice on one system'
  refused '["a",{"task":"a","systems":["ubuntu-latest"]}]' 'extra-checks names a task twice on one system'
}
break_file=go-lib/settings.sh
break_from=" '[.[] | objects | .systems // [] | .[]] - \$os == []'"
break_to=" 'true'"
