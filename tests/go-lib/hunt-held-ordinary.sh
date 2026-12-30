# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# An ordinary failing test is held back in a package where a target ran, and shown in one without.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzY
    ev pass $pa FuzzY
    ev run $pa TestBeside
    ev output $pa TestBeside "x_test.go:3: $word"
    ev fail $pa TestBeside
    ev fail $pa ''
    ev run $pb TestPlain
    ev output $pb TestPlain "y_test.go:3: shown-as-ever"
    ev run $pb TestPlain/sub
    ev fail $pb TestPlain/sub
    ev fail $pb TestPlain
    ev fail $pb ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public
  want_status 1
  no_word
  log_has 'y_test.go:3: shown-as-ever'
  log_has "$pb TestPlain/sub"
  ! grep -qF "the output of $pb" "$out_dir/log" || fail "the package without a target is said to be held"
}
break_file=actions/test-counts/run.sh
break_from='def kept: ($held | length) == 0'
break_to='def kept: (.Test // "" | startswith("Fuzz") | not) or ($held | length) == 0'
