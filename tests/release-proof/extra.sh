# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# extra-checks on a release proof: each task on each system, at the tag's commit, whole (an entry's
# paths do not narrow a tag). A system an entry names is one of os, a timeout a whole 1 to 60 minutes (the tag's budget).
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest","windows-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' "$@"
}
check() {
  plan 'EXTRA_CHECKS=["lint",{"task":"cross","systems":["windows-latest"],"timeout":4,"paths":["x/**"]}]'
  want_exit 0
  want_jq run '."extra-check" == true' 'extra-check on in run'
  want_jq extra '. == [{task:"lint",runner:"ubuntu-latest",minutes:10,"job-minutes":20},{task:"cross",runner:"windows-latest",minutes:4,"job-minutes":14}]' \
    'each task on each system, paths ignored'
  want_says 'extra-check lint on ubuntu-latest, cross on windows-latest'
  plan
  want_jq extra '. == []' 'no entry by default'
  plan 'EXTRA_CHECKS=[{"task":"a","systems":["macos-latest"]}]'
  want_exit 1
  want_says 'go-release-proof: refused: extra-checks names a system that os does not list'
  plan 'EXTRA_CHECKS=["--bad"]'
  want_exit 1
  want_says "go-release-proof: refused: extra-checks holds an entry that is not a task's name"
  plan 'EXTRA_CHECKS=[{"task":"a","timeout":60}]'
  want_jq extra 'map(.minutes) == [60]' 'a tag''s extra-check may take 60 minutes'
  plan 'EXTRA_CHECKS=[{"task":"a","timeout":61}]'
  want_exit 1
  want_says 'go-release-proof: refused: extra-checks holds a timeout that is not a whole number of minutes from 1 to 60'
}
break_file=go-lib/release-plan.sh
break_from='|| refuse "$why"'
break_to='|| true'
