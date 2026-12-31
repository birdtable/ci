# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With task set, the job runs the repository's task instead of go test, and hands it CI_PKGS,
# CI_TEST_TIMEOUT, CI_JOB_DEADLINE (two minutes short of timeout-minutes) and CI_TEST_JSON, where the
# task appends its go test -json events. Its exit status is the step's status output.
check() {
  local start deadline
  start=$(date +%s)
  deadline=$(jq -n -r --argjson s "$((start + 20 * 60 - 120))" '$s | todate')
  stub_cmd go 'echo "go ran: $*" >&2; exit 3'
  stub_cmd task '
echo "task $1 CI_PKGS=$CI_PKGS CI_TEST_TIMEOUT=$CI_TEST_TIMEOUT CI_JOB_DEADLINE=$CI_JOB_DEADLINE"
echo "{\"Action\":\"run\",\"Package\":\"ex.com/a\",\"Test\":\"TestA\"}" >>"$CI_TEST_JSON"
echo "{\"Action\":\"pass\",\"Package\":\"ex.com/a\",\"Test\":\"TestA\"}" >>"$CI_TEST_JSON"
echo "{\"Action\":\"pass\",\"Package\":\"ex.com/a\"}" >>"$CI_TEST_JSON"'
  run go-lib/test.sh TASK=ci CI_PKGS=./a TIMEOUT=900s MINUTES=20 "JOB_START=$start" POLL=0.1
  want_exit 0
  want_says "task ci CI_PKGS=./a CI_TEST_TIMEOUT=900s CI_JOB_DEADLINE=$deadline"
  want_out status 0
  want_not_says 'go ran'
  # The task's exit status goes to the job's test-counts step, which is red on it; test.sh is not.
  stub_cmd task 'exit 2'
  run go-lib/test.sh TASK=ci CI_PKGS=./a TIMEOUT=900s MINUTES=20 "JOB_START=$start" POLL=0.1
  want_exit 0
  want_out status 2
}
break_file=go-lib/test.sh
break_from='if [ -n "${TASK:-}" ]; then
  run_task &'
break_to='if false; then
  run_task &'
