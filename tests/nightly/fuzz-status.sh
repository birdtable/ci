# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: a target is red when go test's status is not 0, whatever its lines say, and
# green when it is 0, with no form among its lines too. The targets after a red one still run.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  targets '
  case $name in
  FuzzQuiet) exit 0 ;;
  FuzzRed) echo PASS; echo "ok  ${tab}example.com/m/a${tab}1.000s"; exit 2 ;;
  *) echo "$word"; exit 0 ;;
  esac' FuzzQuiet FuzzRed FuzzSome
  fuzz VISIBILITY=public
  want_exit 1
  want_no_word
  want_says "::error title=go-lib::fuzz: example.com/m/a FuzzRed failed: no input was saved; go test's other output is not shown"
  want_summary "fuzz: example.com/m/a FuzzRed failed: no input was saved; go test's other output is not shown"
  want_not_says 'FuzzQuiet failed'
  want_not_says 'FuzzSome failed'
  want_says 'fuzz: 3 of 3 targets fuzzed for 30s each'
  # go test's output is gone once it has been read.
  [ -z "$(find "$out_dir" -name 'fuzz.*')" ] || fail "RUNNER_TEMP: want no file of go test's output left"
}
break_file=go-lib/fuzz.sh
break_from='>"$out" 2>&1 || status=$?'
break_to='>"$out" 2>&1 || true'
