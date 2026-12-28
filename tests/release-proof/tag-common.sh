# shellcheck shell=bash
# plan runs release-plan.sh with settings it takes, and the NAME=value pairs given over them. Sourced by the tag cases.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' 'EXTRA_CHECKS=["release"]' "$@"
}
