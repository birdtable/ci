# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# leaks: the plan orders the leak scan on a pull request or a push, even when changes says skip, and
# on nothing else: not a schedule or a dispatch, not with secrets-range: false, not on the canary's target
# run, not on a hunt. gate is red when the scan was ordered and skipped.
plan_leaks() { # $@ NAME=value: prints the plan's run.leaks
  run go-lib/plan.sh SKIP=true TEST=false 'DOMAINS=[]' "$@"
  want_exit 0
  jq -r '.leaks' <<<"$(got run)"
}
check() {
  local s
  for e in pull_request push; do
    s=$(plan_leaks "EVENT=$e")
    [ "$s" = true ] || fail "EVENT=$e: want leaks true, got '$s'"
  done
  for e in schedule workflow_dispatch merge_group ''; do
    s=$(plan_leaks "EVENT=$e")
    [ "$s" = false ] || fail "EVENT=$e: want leaks false, got '$s'"
  done
  s=$(plan_leaks EVENT=pull_request LEAKS=false)
  [ "$s" = false ] || fail "leaks false: want leaks false, got '$s'"
  s=$(plan_leaks EVENT=pull_request TARGET_REPOSITORY=birdtable/go-run)
  [ "$s" = false ] || fail "a canary target run: want leaks false, got '$s'"
  s=$(plan_leaks EVENT=pull_request RUN=TestFlaky)
  [ "$s" = false ] || fail "a hunt: want leaks false, got '$s'"

  run go-lib/gate.sh 'RUN={"unit":false,"leaks":true}' 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"leaks":{"result":"skipped"}}'
  want_exit 1
  want_says 'gate: leaks was skipped, but changes said leaks=true (the leak scan, on a pull request or a push)'
  run go-lib/gate.sh 'RUN={"unit":false,"leaks":true}' 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"leaks":{"result":"failure"}}'
  want_exit 1
  want_says 'gate: leaks failed'
  run go-lib/gate.sh 'RUN={"unit":false,"leaks":true}' 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"leaks":{"result":"success"}}'
  want_exit 0
}
break_file=go-lib/plan.sh
break_from='  case ${EVENT:-} in pull_request | push) leaks=true ;; esac'
break_to='  :'
