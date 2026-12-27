# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The fuzz job's timeout-minutes, which fuzz.sh's deadline reads too, is the caller's fuzz-minutes, and
# 60 when none is given.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' FUZZTIME=2m FUZZ_MINUTES=90 DEPS=false
  want_exit 0
  want_jq fuzz '. == [{runner: "ubuntu-latest", domain: "fuzz", minutes: 90, fuzztime: "2m"}]' "the caller's 90 minutes"
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' FUZZTIME=2m DEPS=false
  want_exit 0
  want_jq fuzz '.[0].minutes == 60' '60 minutes when none is given'
}
break_file=go-lib/plan.sh
break_from='domain: "fuzz", minutes: $minutes,'
break_to='domain: "fuzz", minutes: 60,'
