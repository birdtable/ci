# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With names true, a fuzz target's package lists identifiers: never a seed's name, and ? for a name that
# is none.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzX
    ev run $pa "FuzzX/$word"
    ev pass $pa "FuzzX/$word"
    ev pass $pa FuzzX
    ev run $pa "Test $word"
    ev pass $pa "Test $word"
    ev pass $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public NAMES=true
  want_status 0
  no_word
  log_has "pass $pa FuzzX"
  log_has "pass $pa ?"
}
break_file=actions/test-counts/run.sh
break_from='then ident else listed end'
break_to='then listed else listed end'
