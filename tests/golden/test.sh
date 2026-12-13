# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# golden-test.sh: the one command is `go test -count=1 -run <pattern> <package> -update`, with the pattern and
# the package each one argument, whatever they hold, and go test's own status is the step's.
check() {
  stub_cmd go 'printf "%s\n" "$@" >"$GO_ARGS"; exit "${GO_STATUS:-0}"'
  run go-lib/golden-test.sh "GO_ARGS=$out_dir/args" 'PATTERN=^(TestA|TestB)$ x' PKG=./internal/journeys
  want_exit 0
  [ "$(tr '\n' '|' <"$out_dir/args")" = 'test|-count=1|-run|^(TestA|TestB)$ x|./internal/journeys|-update|' ] ||
    fail "go's arguments: got '$(tr '\n' '|' <"$out_dir/args")'"

  run go-lib/golden-test.sh "GO_ARGS=$out_dir/args" GO_STATUS=3 PATTERN=TestA PKG=./...
  want_exit 3
  [ "$(tr '\n' '|' <"$out_dir/args")" = 'test|-count=1|-run|TestA|./...|-update|' ] ||
    fail "go's arguments: got '$(tr '\n' '|' <"$out_dir/args")'"
}
break_file=go-lib/golden-test.sh
break_from='"$PKG" -update'
break_to='"$PKG"'
