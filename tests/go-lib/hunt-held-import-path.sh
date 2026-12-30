# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With a task, a test event with an ImportPath and no Package is held: its test's name is in neither the
# list, the annotation, the summary nor the held line.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    jq -nc --arg a run --arg p $pa --arg t "Test said: $word" '{Action: $a, ImportPath: $p, Test: $t}'
    jq -nc --arg a fail --arg p $pa --arg t "Test said: $word" '{Action: $a, ImportPath: $p, Test: $t}'
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public HUNT_TASK=true NAMES=true
  want_status 1
  no_word
  log_has ' ?'
}
break_file=actions/test-counts/run.sh
break_from=', (.Package // "" | pkg)]'
break_to=']'
