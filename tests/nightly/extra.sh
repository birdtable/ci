# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly runs the repository's extra-checks on a moved night, each task on each of its systems,
# an entry's paths not narrowing a night (the whole tree is the night's), and none on an unmoved main,
# which tested nothing. Its settings take a system of os-pr or os-extra, as go-lib.yml's of checks-os.
list='["lint",{"task":"cross","paths":["tools/**"],"systems":["windows-latest"],"timeout":5}]'
night() { run go-lib/plan.sh NIGHTLY=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
  'OS=["ubuntu-latest","windows-latest"]' FUZZTIME=off DEPS=false "EXTRA_CHECKS=$list" "$@"; }
check() {
  night MOVED=true
  want_exit 0
  want_jq run '."extra-check" == true' 'extra-check on a moved night'
  want_jq extra 'map("\(.task) \(.runner) \(.minutes)") == ["lint ubuntu-latest 10", "cross windows-latest 5"]' \
    'each task on each system, paths or not'
  night MOVED=false
  want_jq run '."extra-check" == false' 'no extra-check on an unmoved main'
  want_jq extra 'length == 0' 'no entry on an unmoved main'
  run go-lib/settings.sh NIGHTLY=true 'OS_PR=["ubuntu-latest"]' 'OS_EXTRA=["windows-latest"]' "EXTRA_CHECKS=$list"
  want_exit 0
  run go-lib/settings.sh NIGHTLY=true 'OS_PR=["ubuntu-latest"]' 'OS_EXTRA=[]' "EXTRA_CHECKS=$list"
  want_exit 1
  want_says 'go-lib: refused: extra-checks names a system that os-pr and os-extra does not list'
  # The night's budget: a timeout is up to 60 minutes here, and the job takes it; go-lib.yml's stays 10.
  for t in 1 60; do
    run go-lib/settings.sh NIGHTLY=true 'OS_PR=["ubuntu-latest"]' OS_EXTRA=[] "EXTRA_CHECKS=[{\"task\":\"heavy\",\"timeout\":$t}]"
    want_exit 0
  done
  for t in 0 61 5.5 '"60"'; do
    run go-lib/settings.sh NIGHTLY=true 'OS_PR=["ubuntu-latest"]' OS_EXTRA=[] "EXTRA_CHECKS=[{\"task\":\"heavy\",\"timeout\":$t}]"
    want_exit 1
    want_says 'go-lib: refused: extra-checks holds a timeout that is not a whole number of minutes from 1 to 60'
  done
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off DEPS=false 'EXTRA_CHECKS=[{"task":"heavy","timeout":60}]'
  want_jq extra 'map("\(.task) \(.minutes)") == ["heavy 60"]' 'the 60 minutes reach the job'
}
break_file=go-lib/plan.sh
break_from='IN("unit", "os-leg", "race", "parts", "live", "extra-check", "fuzz"'
break_to='IN("unit", "os-leg", "race", "parts", "live", "fuzz"'
