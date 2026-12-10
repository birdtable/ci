# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An Intel macOS runner's legs are report-only: they go to the report matrix, which the os-report job
# runs and gate does not need, the summary says so, and gate stays green whatever they did.
check() {
  run go-lib/plan.sh TEST=true GRAGAS=off DOMAINS='["all"]' OS='["ubuntu-latest","macos-latest","macos-13"]' RACE=off
  want_exit 0
  want_jq report 'length == 1 and .[0].runner == "macos-13"' 'the Intel leg in the report matrix'
  want_jq legs 'map(.runner) == ["macos-latest"]' 'only the Apple silicon leg among the gated legs'
  want_jq run 'has("os-report") | not' 'no os-report key in run, so gate never reads it'
  want_summary 'os: macos-13 is report-only'
  local plan
  plan=$(got run)
  run go-lib/gate.sh "RUN=$plan" \
    'NEEDS={"changes":{"result":"success"},"unit":{"result":"success"},"os-leg":{"result":"success"},"race":{"result":"skipped"},"parts":{"result":"skipped"},"static":{"result":"skipped"},"build-matrix":{"result":"skipped"},"workflow-lint":{"result":"skipped"},"leaks":{"result":"skipped"},"deps":{"result":"skipped"},"docs":{"result":"skipped"},"api":{"result":"skipped"},"live":{"result":"skipped"},"extra-check":{"result":"skipped"},"gragas":{"result":"skipped"},"hunt":{"result":"skipped"}}'
  want_exit 0
  want_out gate success
}
break_file=go-lib/plan.sh
break_from='    if is_intel_macos "$r"; then'
break_to='    if false; then'
