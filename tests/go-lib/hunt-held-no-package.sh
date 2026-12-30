# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Beside a held package, an event of no package is held back: a build's text and an output event.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzY
    ev pass $pa FuzzY
    ev fail $pa ''
    jq -nc --arg o "build $word" '{Action: "build-output", Output: ($o + "\n")}'
    jq -nc --arg o "panic: test timed out after 1s $word" '{Action: "output", Output: ($o + "\n")}'
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public
  want_status 1
  no_word
  log_has "test-counts: the output of $pa is held back"
}
break_file=actions/test-counts/run.sh
break_from='. != "" and (pkg'
break_to='(pkg'
