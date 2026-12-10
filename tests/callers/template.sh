# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Task renders a cmd or env value holding {{ as a Go template, a missing key as "": a moved
# `go list -f '{{.ImportPath}}'` would print nothing and its check pass on every tree. Each {{ is
# written as the template that prints it, so the task runs the step as GitHub did.
check() {
  local cmd fmt
  put repo/go.mod 'module example.com/template'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' '  untested:' \
    '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    env:' "      FMT: '{{.Dir}}'" '    steps:' \
    "      - run: test -z \"\$(go list -f '{{if not .TestGoFiles}}{{.ImportPath}}{{end}}' ./...)\""
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  cmd=$("${YQ:-yq}" '.tasks["check-untested"].cmds[0]' "$work/repo/Taskfile.yml")
  [ "$cmd" = "test -z \"\$(go list -f '{{\"{{\"}}if not .TestGoFiles}}{{\"{{\"}}.ImportPath}}{{\"{{\"}}end}}' ./...)\"" ] ||
    fail "check-untested: want each {{ written as {{\"{{\"}}, got $cmd"
  fmt=$("${YQ:-yq}" '.tasks["check-untested"].env.FMT' "$work/repo/Taskfile.yml")
  [ "$fmt" = '{{"{{"}}.Dir}}' ] || fail "check-untested: want env FMT's {{ written as {{\"{{\"}}, got $fmt"
}
# The {{ is written as it was, and Task renders the check away.
break_file=tools/callers/generate.mjs
break_from="  const literal = (s) => s.replaceAll('{{', '{{\"{{\"}}');"
break_to="  const literal = (s) => s;"
