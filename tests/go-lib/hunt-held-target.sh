# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A failing fuzz target, on a saved input: neither its output nor the input's name is shown, the run is
# as red, and the log says how to run it. An empty or unknown visibility holds as public does.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzX
    ev run $pa "FuzzX/$word"
    ev output $pa "FuzzX/$word" "x_test.go:9: input $word"
    ev fail $pa "FuzzX/$word"
    ev fail $pa FuzzX
    ev fail $pa ''
  } >"$work/e.jsonl"
  local v
  for v in public '' secret; do
    counts HUNT=true "HUNT_VISIBILITY=$v"
    want_status 1
    no_word
    log_has 'tests: 0 passed, 2 failed'
    log_has "::error title=test-counts::failed (2): $pa FuzzX"
    log_has "test-counts: the output of $pa is held back in this run, as a fuzz target ran in it. Run it in a checkout: go test -run '^(FuzzX)\$' $pa"
    want_summary "| failed | \`$pa\` | \`FuzzX\` |"
  done
}
break_file=actions/test-counts/run.sh
break_from='then .[1] |= ident else'
break_to='then . else'
