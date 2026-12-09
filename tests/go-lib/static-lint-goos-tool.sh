# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# lint-goos with golangci-lint pinned in tools/golangci-lint.mod: the tool is built for the runner's
# own system first and run by the path go tool -n names, so GOOS reaches golangci-lint alone and
# never the go that builds it. PATH leaves out every folder holding a golangci-lint of its own.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  put go.mod 'module example.com/m'
  put a.go 'package a'
  put tools/golangci-lint.mod 'module example.com/m/tools'
  commit_work head >/dev/null
  stub_cmd gofmt ':'
  stub_cmd go 'echo "go GOOS=${GOOS:-} $*" >>"$CALLS"
case "$1 $2" in "tool -n") echo "$BUILT" ;; esac'
  stub_cmd built-lint 'echo "built-lint GOOS=${GOOS:-} $*" >>"$CALLS"'
  local path='' d
  while IFS= read -r d; do
    [ -n "$d" ] && ! [ -x "$d/golangci-lint" ] && path="$path:$d"
  done < <(tr ':' '\n' <<<"$PATH")

  : >"$work/calls"
  run go-lib/static.sh 'LINT_GOOS=["windows"]' RUNNER_OS=Linux "CALLS=$work/calls" "BUILT=$stub/built-lint" \
    "PATH=$stub$path"
  want_exit 0
  grep -q "^go GOOS= tool -modfile=.*/work/tools/golangci-lint.mod golangci-lint version$" "$work/calls" ||
    fail "go tool: want the tool built for this system first, got '$(calls)'"
  grep -q '^built-lint GOOS=windows run ./...$' "$work/calls" ||
    fail "golangci-lint: want the built tool run with GOOS=windows, got '$(calls)'"
  grep -q '^go GOOS=windows' "$work/calls" && fail "go: want no go run with GOOS=windows, got '$(calls)'"
  return 0
}
break_file=go-lib/static.sh
break_from='    lint=$built'
break_to='    :'
