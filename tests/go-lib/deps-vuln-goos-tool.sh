# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# vuln-goos with govulncheck pinned in tools/govulncheck.mod: the tool is built for the runner's own
# system first and run by the path go tool -n names, so GOOS reaches govulncheck alone and never the
# go that builds it. PATH leaves out every folder holding a govulncheck of its own.
calls() { tr '\n' '|' <"$work/calls"; }
check() {
  put go.mod 'module example.com/m'
  put tools/govulncheck.mod 'module example.com/m/tools'
  commit_work 'a library' >/dev/null
  stub_cmd go 'echo "go GOOS=${GOOS:-} $*" >>"$CALLS"
case "$1 $2" in "tool -n") echo "$BUILT" ;; esac'
  stub_cmd built-vuln 'echo "built-vuln GOOS=${GOOS:-} CGO=${CGO_ENABLED:-} $*" >>"$CALLS"'
  local path='' d
  while IFS= read -r d; do
    [ -n "$d" ] && ! [ -x "$d/govulncheck" ] && path="$path:$d"
  done < <(tr ':' '\n' <<<"$PATH")

  : >"$work/calls"
  run go-lib/deps.sh 'MODULES=["."]' 'VULN_GOOS=["windows"]' "CALLS=$work/calls" "BUILT=$stub/built-vuln" \
    "PATH=$stub$path"
  want_exit 0
  grep -q "^go GOOS= tool -modfile=.*/work/tools/govulncheck.mod govulncheck -version$" "$work/calls" ||
    fail "go tool: want the tool built for this system first, got '$(calls)'"
  grep -q '^built-vuln GOOS=windows CGO=0 ./...$' "$work/calls" ||
    fail "govulncheck: want the built tool run with GOOS=windows, got '$(calls)'"
  grep -q '^go GOOS=windows' "$work/calls" && fail "go: want no go run with GOOS=windows, got '$(calls)'"
  return 0
}
break_file=go-lib/deps.sh
break_from='    vuln=$built'
break_to='    :'
