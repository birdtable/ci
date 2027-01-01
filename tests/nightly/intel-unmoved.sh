# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A run that takes the Intel legs runs them on an unmoved main too, since their day comes once a week: not under
# scan-only, and nothing else of an unmoved night changes.
check() {
  local in=(NIGHTLY=true MOVED=false TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]'
    'OS=["ubuntu-latest","macos-26-intel"]' FUZZTIME=off)
  run go-lib/plan.sh "${in[@]}" INTEL=true
  want_exit 0
  want_jq report '[.[].runner] == ["macos-26-intel"]' 'the Intel legs on their day'
  want_jq legs '. == []' 'no other leg'
  want_jq run '[.[]] | map(select(.)) | length == 1' 'deps alone among the jobs gate reads'
  want_summary "the vulnerability scan alone, and the Intel legs, whose run this is"

  run go-lib/plan.sh "${in[@]}" INTEL=false
  want_exit 0
  want_jq report '. == []' 'another day'
  want_no_summary 'Intel legs, whose run this is'

  run go-lib/plan.sh "${in[@]}" INTEL=true SCAN_ONLY=true
  want_exit 0
  want_jq report '. == []' 'scan-only'
}
break_file=go-lib/plan.sh
break_from='    [ "${INTEL:-}" = true ] && [ "${SCAN_ONLY:-false}" != true ] || report='\'''\'''
break_to='    report='\'''\'''
