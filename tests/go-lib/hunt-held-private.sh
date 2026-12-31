# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A private or internal run shows all, byte for byte as a run that is no hunt does: the task's output,
# the test's, the input's name.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzX
    ev run $pa "FuzzX/$word"
    ev output $pa "FuzzX/$word" "input $word"
    ev fail $pa "FuzzX/$word"
    ev fail $pa FuzzX
    ev fail $pa ''
  } >"$work/e.jsonl"
  plain() { sed 's/::stop-commands::.*//; s/^::[0-9a-f]*::$//' "$out_dir/log"; cat "$out_dir/summary"; }
  counts NAMES=true
  has_word
  local today v
  today=$(plain)
  stub_cmd task "echo task-$word"
  for v in private internal; do
    counts HUNT=true "HUNT_VISIBILITY=$v" NAMES=true
    want_status 1
    [ "$(plain)" = "$today" ] || fail "$v: test-counts shows something else than a run that is no hunt"
    run go-lib/test.sh TASK=hunt POLL=0.1 "HUNT_VISIBILITY=$v" CI_TEST_JSON="$work/t.jsonl"
    log_has "task-$word"
  done
}
break_file=actions/test-counts/run.sh
break_from='  private | internal) ;;'
break_to='  internal) ;;'
