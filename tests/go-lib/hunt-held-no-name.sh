# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A crash's text under no test is held back with its package.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzY
    ev pass $pa FuzzY
    ev output $pa '' "panic: $word"
    ev fail $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public
  want_status 1
  no_word
  log_has "test-counts: the output of $pa is held back"
}
break_file=actions/test-counts/run.sh
break_from='or (.Package // .ImportPath // "" | . != ""'
break_to='or .Test == null or (.Package // .ImportPath // "" | . != ""'
