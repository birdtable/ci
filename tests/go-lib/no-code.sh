# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A change that reaches no code (changes says skip), on no pull request or push, runs nothing but
# public-text: every key of the plan's run is false, and gate is green on every job skipped. (On a
# pull request or a push the leak scan still runs: plan-leaks.)
skipped_all='{"changes":{"result":"success"},"unit":{"result":"skipped"},"os-leg":{"result":"skipped"},"race":{"result":"skipped"},"parts":{"result":"skipped"},"static":{"result":"skipped"},"build-matrix":{"result":"skipped"},"workflow-lint":{"result":"skipped"},"deps":{"result":"skipped"},"docs":{"result":"skipped"},"api":{"result":"skipped"},"live":{"result":"skipped"},"extra-check":{"result":"skipped"},"gragas":{"result":"skipped"},"leaks":{"result":"skipped"},"hunt":{"result":"skipped"}}'
check() {
  run go-lib/plan.sh SKIP=true FULL=false TEST=false STATIC=false DOCS=false DEPS=false API_ON=false \
    'DOMAINS=[]' 'RACE_PARTS=[]' 'OS=[]' 'TARGETS=[]' LIVE=false
  want_exit 0
  want_jq run 'type == "object" and all(.[]; . == false)' 'every job off'
  local plan
  plan=$(got run)
  run go-lib/gate.sh "RUN=$plan" "NEEDS=$skipped_all"
  want_exit 0
  want_out gate success
  want_says "gate: nothing to build, lint or test, on changes' word"
}
break_file=go-lib/plan.sh
break_from='"workflow-lint": $full'
break_to='"workflow-lint": true'
