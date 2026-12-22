# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps judges the go.sum the commit holds. One that lacks a line, and one the commit lacks whole, are red by
# module name though a step before deps.sh, as a prepare that downloads, has repaired both.
check() {
  local m line='example.com/x v1.0.0 h1:x='
  for m in . tools/gate tools/new; do put "$m/go.mod" 'module example.com/m' 'require example.com/x v1.0.0'; done
  put go.sum "$line"
  put tools/gate/go.sum
  commit_work 'a go.sum short of a line, and one missing' >/dev/null
  put tools/gate/go.sum "$line"
  put tools/new/go.sum "$line"
  stub_cmd go '
[ "$*" != "mod tidy -diff" ] || grep -qx "example.com/x v1.0.0 h1:x=" go.sum || { echo "+example.com/x v1.0.0 h1:x="; exit 1; }'
  stub_cmd govulncheck ':'
  run go-lib/deps.sh 'MODULES=[".","tools/gate","tools/new"]'
  want_exit 1
  want_says '::error title=go-lib::deps: go mod tidy: module tools/gate: tidy would change go.mod or go.sum, as above'
  want_says '::error title=go-lib::deps: go mod tidy: module tools/new: tidy would change go.mod or go.sum, as above'
  want_not_says 'deps: go mod tidy: module .:'
  want_says 'deps: module tools/gate: a step before this check, such as prepare, had changed go.sum: it is put back as the commit holds it, and judged so'
  want_says 'deps: module tools/new: a step before this check, such as prepare, had changed go.sum'
  want_not_says 'deps: module .: a step before this check'
}
break_file=go-lib/deps.sh
break_from='    as_committed "$m"
'
break_to=''
