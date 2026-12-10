# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# lint-summary: with it on, golangci-lint also runs over the whole tree on each system, with no new-from-rev, as a
# run that gates nothing (findings are exit 1, which stays green; any other exit is red), and the job summary holds
# one table, the findings by linter with an all row, a finding that two systems report counted once. Off, which is
# the default, golangci-lint is called as it was and no summary is written.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  local tmp="$work/tmp" sum="$work/summary"
  put go.mod 'module example.com/m'
  put a.go 'package a'
  commit_work head >/dev/null
  stub_cmd gofmt ':'
  stub_cmd go ':'
  # linux reports errcheck in a.go and revive in b.go; windows the same errcheck and one more in c.go.
  stub_cmd golangci-lint 'echo "golangci-lint GOOS=${GOOS:-} $*" >>"$CALLS"
for a in "$@"; do case $a in --output.json.path=*) out=${a#--output.json.path=} ;; esac; done
[ -z "${out:-}" ] || {
  case "${GOOS:-}" in
    windows) printf "%s" "{\"Issues\":[{\"FromLinter\":\"errcheck\",\"Text\":\"t\",\"Pos\":{\"Filename\":\"a.go\",\"Line\":1,\"Column\":1}},{\"FromLinter\":\"errcheck\",\"Text\":\"t\",\"Pos\":{\"Filename\":\"c.go\",\"Line\":3,\"Column\":1}}]}" >"$out" ;;
    *) printf "%s" "{\"Issues\":[{\"FromLinter\":\"errcheck\",\"Text\":\"t\",\"Pos\":{\"Filename\":\"a.go\",\"Line\":1,\"Column\":1}},{\"FromLinter\":\"revive\",\"Text\":\"t\",\"Pos\":{\"Filename\":\"b.go\",\"Line\":2,\"Column\":1}}]}" >"$out" ;;
  esac
}'

  mkdir -p "$tmp"
  : >"$sum"
  : >"$work/calls"
  run go-lib/static.sh 'LINT_GOOS=["linux","windows"]' LINT_SUMMARY=true LINT_NEW_FROM_REV=HEAD RUNNER_OS=Linux "CALLS=$work/calls" "RUNNER_TEMP=$tmp" "GITHUB_STEP_SUMMARY=$sum"
  want_exit 0
  grep -qF -- '--output.json.path=' "$work/calls" || fail "golangci-lint: lint-summary on, want a JSON output path, got '$(calls)'"
  ! grep -F -- '--output.json.path=' "$work/calls" | grep -qF -- '--new-from-rev' || fail "golangci-lint: the count wants the whole tree, got a new-from-rev run: '$(calls)'"
  grep -F -- '--new-from-rev' "$work/calls" | grep -qvF -- '--output.json.path=' || fail "golangci-lint: the gating run keeps its new-from-rev, got '$(calls)'"
  [ "$(grep -c '^| errcheck | 2 |$' "$sum")" = 1 ] || fail "summary: want errcheck 2 (one finding on two systems counted once), got '$(tr '\n' '|' <"$sum")'"
  [ "$(grep -c '^| revive | 1 |$' "$sum")" = 1 ] || fail "summary: want revive 1, got '$(tr '\n' '|' <"$sum")'"
  [ "$(grep -c '^| all | 3 |$' "$sum")" = 1 ] || fail "summary: want all 3, got '$(tr '\n' '|' <"$sum")'"

  rm -f "$sum"
  : >"$work/calls"
  run go-lib/static.sh LINT_SUMMARY=false RUNNER_OS=Linux "CALLS=$work/calls" "RUNNER_TEMP=$tmp" "GITHUB_STEP_SUMMARY=$sum"
  want_exit 0
  [ "$(calls)" = 'golangci-lint GOOS= run ./...|' ] || fail "golangci-lint: lint-summary off, want the call as it was, got '$(calls)'"
  [ ! -s "$sum" ] || fail "summary: lint-summary off, want none, got '$(tr '\n' '|' <"$sum")'"
}
break_file=go-lib/static.sh
break_from="  key='[.FromLinter, .Pos.Filename, .Pos.Line, .Pos.Column, .Text]'"
break_to="  key='[.FromLinter]'"
