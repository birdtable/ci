# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With a task, a test named by a line of text is ? in the list, the annotations, the summary and the
# held line.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa "Test said: $word"
    ev fail $pa "Test said: $word"
    ev fail $pa ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public HUNT_TASK=true NAMES=true
  want_status 1
  no_word
  log_has "fail $pa ?"
  log_has "go test $pa"
}
break_file=go-lib/names.sh
break_from='or test("^[0-9]|[^A-Za-z0-9_]")'
break_to='or false'
