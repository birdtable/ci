# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps is red where the commit cannot be read: whether go.mod and go.sum are the commit's is then not known.
check() {
  put go.mod 'module example.com/m'
  stub_cmd go ':'
  stub_cmd govulncheck ':'
  run go-lib/deps.sh 'MODULES=["."]'
  want_exit 1
  want_says '::error title=go-lib::deps: module .: the commit could not be read, so its go.mod and go.sum are not judged'
}
break_file=go-lib/deps.sh
break_from='bad "deps: module $1: the commit could not be read,'
break_to='echo "deps: module $1: the commit could not be read,'
