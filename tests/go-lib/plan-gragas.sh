# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# gragas: the plan orders the gragas job whenever changes found a file beyond the changelog, .changes
# and images (skip false), a pull request of documents alone included, on the first system of checks-os,
# and never with gragas: off. gate is red when it was ordered and skipped.
plan_gragas() { # $@ NAME=value: prints the plan's run.gragas and the job's matrix
  run go-lib/plan.sh TEST=false 'DOMAINS=[]' "$@"
  want_exit 0
  echo "$(jq -r '.gragas' <<<"$(got run)") $(got gragas)"
}
check() {
  local s
  s=$(plan_gragas SKIP=false DOCS=true)
  [ "$s" = 'true [{"runner":"ubuntu-latest"}]' ] || fail "documents alone: want gragas on ubuntu-latest, got '$s'"
  s=$(plan_gragas SKIP=true)
  [ "$s" = 'false []' ] || fail "nothing but a changelog or an image: want no gragas, got '$s'"
  s=$(plan_gragas SKIP=false GRAGAS=off)
  [ "$s" = 'false []' ] || fail "gragas: off: want no gragas, got '$s'"
  s=$(plan_gragas SKIP=false GRAGAS=blocking 'CHECKS_OS=["macos-latest","ubuntu-latest"]')
  [ "$s" = 'true [{"runner":"macos-latest"}]' ] || fail "two checks-os systems: want the first alone, got '$s'"

  run go-lib/gate.sh 'RUN={"unit":false,"gragas":true}' 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"gragas":{"result":"skipped"}}'
  want_exit 1
  want_says 'gate: gragas was skipped, but changes said skip=false'
  run go-lib/gate.sh 'RUN={"unit":false,"gragas":true}' 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"gragas":{"result":"success"}}'
  want_exit 0
}
break_file=go-lib/plan.sh
break_from='[ "${SKIP:-false}" != true ]'
break_to='false'
