# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A crash ends the package, and its text can stand under another test's name: held back with the package.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzY
    ev pass $pa FuzzY
    ev run $pa TestOther
    ev output $pa TestOther "panic: $word"
    ev fail $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public
  want_status 1
  no_word
  log_has "go test -run '^(FuzzY|TestOther)\$' $pa"
}
break_file=actions/test-counts/run.sh
break_from='    | select(kept)'
break_to='    | select(true)'
