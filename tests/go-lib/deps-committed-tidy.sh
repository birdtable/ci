# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# deps is green where the commit's go.mod and go.sum are tidy, though prepare changed both; it says so, and
# leaves them as the commit holds them. A module whose go.mod prepare wrote is judged as it is.
check() {
  put go.mod 'module example.com/m'
  put go.sum 'example.com/x v1.0.0 h1:x='
  commit_work 'a tidy library' >/dev/null
  put go.mod 'module example.com/m' 'require example.com/y v1.0.0'
  put go.sum 'example.com/x v1.0.0 h1:x=' 'example.com/y v1.0.0 h1:y='
  put made/go.mod 'module example.com/made'
  stub_cmd go '[ "$*" != "mod tidy -diff" ] || ! grep -n example.com/y go.mod go.sum'
  stub_cmd govulncheck ':'
  run go-lib/deps.sh 'MODULES=[".","made"]'
  want_exit 0
  want_says 'deps: module .: a step before this check, such as prepare, had changed go.mod: it is put back'
  want_says 'deps: module .: a step before this check, such as prepare, had changed go.sum: it is put back'
  want_says 'deps: module made: the commit holds no go.mod for it, so its files are judged as they are here'
  [ -z "$(in_work git diff --name-only HEAD)" ] || fail "want the commit's files, got $(in_work git diff HEAD | tr '\n' '|')"
}
break_file=go-lib/deps.sh
break_from='for f in go.mod go.sum; do'
break_to='for f in go.sum; do'
