# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: what go test writes to stderr is read as its stdout is. A form is shown, and
# any other line, a build fault's too, is not shown.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  targets '
  { echo "# example.com/m/a [example.com/m/a.test]"; echo "a/a_test.go:3:7: undefined: $word"; } >&2
  echo "testing: warning: no tests to run" >&2
  echo "FAIL${tab}example.com/m/a [build failed]"
  exit 1' FuzzOne
  fuzz VISIBILITY=public
  want_exit 1
  want_no_word
  want_line 'testing: warning: no tests to run'
  want_line $'FAIL\texample.com/m/a [build failed]'
  want_line "::error title=go-lib::fuzz: example.com/m/a FuzzOne failed: no input was saved; go test's other output is not shown"
}
break_file=go-lib/fuzz.sh
break_from='>"$out" 2>&1 || status=$?'
break_to='>"$out" || status=$?'
