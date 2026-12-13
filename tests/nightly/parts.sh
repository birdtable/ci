# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The nightly's plan with a domain in parts: its unit, os-leg and race entries are split, and run names
# parts, the job that checks them, among the nightly's own jobs (its gate reads every key as a need).
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest"]' 'PARTS={"core":2}' FUZZTIME=off DEPS=false
  want_exit 0
  want_jq run '.parts == true' 'run names the parts job'
  want_jq unit 'map([.part, .parts]) == [[1,2],[2,2]]' 'the unit job in two parts'
  want_jq legs 'map([.runner, .part, .parts]) == [["windows-latest",1,2],["windows-latest",2,2]]' 'the os leg in two parts'
  want_jq race 'map(.part) == [1,2]' 'the race job in two parts'
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' FUZZTIME=off DEPS=false
  want_jq run '.parts == false' 'no parts job without a domain in parts'
  run go-lib/plan.sh NIGHTLY=true MOVED=false TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' 'PARTS={"core":2}' FUZZTIME=off DEPS=false
  want_jq run '.parts == false' 'an unmoved main runs no parts'
}
break_file=go-lib/plan.sh
break_from='"race", "parts", "live"'
break_to='"race", "live"'
