# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# What a caller's task prints, on either stream or into the summary, is not shown, and the exit status
# stands; the events the task wrote are held back too, a fuzz target among them or none.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  stub_cmd task "echo $word
echo $word >&2
echo $word >>\"\$GITHUB_STEP_SUMMARY\"
exit 1"
  run go-lib/test.sh TASK=hunt POLL=0.1 HUNT_VISIBILITY=public CI_TEST_JSON="$work/e.jsonl"
  want_status 0
  want_out status 1
  no_word
  log_has 'what the task prints is held back in this run. Run it in a checkout: task hunt'
  {
    ev run $pa TestPlain
    ev output $pa TestPlain "$word"
    ev fail $pa TestPlain
    ev fail $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public HUNT_TASK=true
  want_status 1
  no_word
  log_has "as a task wrote its events. Run it in a checkout: go test -run '^(TestPlain)\$' $pa"
}
break_file=go-lib/test.sh
break_from='$cmd "$TASK" >/dev/null 2>&1'
break_to='$cmd "$TASK"'
