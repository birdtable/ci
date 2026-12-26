# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The release proof's plan hands the job's minutes on in each extra-check row.
check() {
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest","windows-latest"]' 'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' \
    'BUILD_TARGETS=["linux/amd64"]' API=true 'MODULES=["."]' 'EXTRA_CHECKS=["lint",{"task":"cross","systems":["windows-latest"],"timeout":60}]'
  want_exit 0
  want_jq extra 'map([.minutes, ."job-minutes"]) == [[10,20],[60,70]]' "each row with its job's minutes"
}
break_file=go-lib/release-plan.sh
break_from='minutes, "job-minutes"}'
break_to='minutes}'
