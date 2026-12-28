# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A task's own count is not known, so a task job's record holds each test once however often it ran.
# shellcheck source=/dev/null
. "$suite_dir/parts-ran-common.sh"

task_stub='
for i in 1 2; do
  for t in TestOne TestTwo; do
    echo "{\"Action\":\"run\",\"Package\":\"example.com/a\",\"Test\":\"$t\"}" >>"$CI_TEST_JSON"
    echo "{\"Action\":\"pass\",\"Package\":\"example.com/a\",\"Test\":\"$t\"}" >>"$CI_TEST_JSON"
  done
done'

check() {
  stub_cmd task "$task_stub"
  job TASK=ci
  judge
  want_exit 0
  want_summary '2 tests listed, 2 runs'
}
break_file=go-lib/part.sh
break_from='if $task != "" then unique'
break_to='if false then unique'
