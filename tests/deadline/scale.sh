# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# go test's own -timeout on macOS is test-timeout × deadline-scale, and the deadline line says so:
# 10m with scale 2 is "10m × 2 on macos-latest" in the line a timed-out package gets.
check() {
  run go-lib/plan.sh TEST=true DOMAINS='["all"]' OS='["macos-latest"]' TEST_TIMEOUT=10m DEADLINE_SCALE=2
  want_exit 0
  want_jq legs '.[0].label == "10m × 2 on macos-latest"' 'the label 10m × 2 on macos-latest'
  want_jq legs '.[0].timeout == "1200s"' 'go test -timeout 20m on macOS'
  local label
  label=$(got legs | jq -r '.[0].label')
  put events.json '{"Action":"start","Package":"example.com/m/slow"}' \
    '{"Action":"output","Package":"example.com/m/slow","Output":"panic: test timed out after 20m0s\n"}' \
    '{"Action":"fail","Package":"example.com/m/slow"}'
  run go-lib/counts.sh CI_TEST_JSON=events.json STATUS=1 JOB=os-leg "LABEL=$label"
  want_exit 1
  want_says 'unit: deadline: os-leg passed 20m0s (10m × 2 on macos-latest): example.com/m/slow'
  want_not_says 'failed with no test failed'
}
break_file=go-lib/plan.sh
break_from='    k=$scale'
break_to='    k=1'
