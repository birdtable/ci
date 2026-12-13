# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# prepare and cleanup on a release proof, as in go-lib.yml: a script inside the repository. The plan
# refuses an absolute path, one that climbs out with .., or a backslash, before any job runs.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' "$@"
}
check() {
  plan PREPARE=scripts/prepare.sh CLEANUP=scripts/cleanup.sh
  want_exit 0
  plan
  want_exit 0
  plan CLEANUP=/etc/passwd
  want_exit 1
  want_says 'go-release-proof: refused: cleanup script /etc/passwd is not a path inside the repository'
  plan PREPARE=../x.sh
  want_exit 1
  want_says 'prepare script ../x.sh is not a path inside the repository'
  plan PREPARE=a/../../x.sh
  want_exit 1
}
break_file=go-lib/release-plan.sh
break_from='  case $p in /* | ../* | */../* | *\\*) refuse'
break_to='  case $p in /nothing) refuse'
