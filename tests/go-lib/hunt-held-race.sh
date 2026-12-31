# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A race report in the output of a held package stays out of the log, filed under a test that passed or
# under none.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzX
    ev pass $pa FuzzX
    ev run $pa TestPasses
    ev output $pa TestPasses "WARNING: DATA RACE"
    ev output $pa TestPasses "  stack-$word"
    ev output $pa TestPasses "=================="
    ev pass $pa TestPasses
    ev output $pa '' "WARNING: DATA RACE"
    ev output $pa '' "  package-$word"
    ev run $pa TestFails
    ev fail $pa TestFails
    ev fail $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public
  want_status 1
  no_word
  log_has "the output of $pa is held back"
}
break_file=actions/test-counts/run.sh
break_from='| select(kept)'
break_to=''
