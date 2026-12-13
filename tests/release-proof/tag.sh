# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The tag input of a release proof: the plan refuses a tag that is not empty, vX.Y.Z or vX.Y.Z-rc.N and
# passes the rest on as version; release-tag.sh is red on a tag GitHub does not hold or one at another
# commit than tag-sha; an extra-check task gets VERSION when it is set and none when it is empty.
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' 'EXTRA_CHECKS=["release"]' "$@"
}
tagged() { run go-lib/release-tag.sh "TAG=$1" "SHA=$2" REPO=birdtable/skein GH_TOKEN=t; }
check() {
  plan
  want_exit 0
  want_out version ''
  plan TAG=v1.4.0
  want_exit 0
  want_out version v1.4.0
  plan TAG=v1.5.0-rc.2
  want_exit 0
  want_out version v1.5.0-rc.2
  local bad
  for bad in v1.4 1.4.0 v1.4.0-ci-test v1.4.0-rc.x 'v1.4.0 ' main v1.4.0-rc.1-x; do
    plan "TAG=$bad"
    want_exit 1
    want_says 'go-release-proof: refused: tag is not empty, vX.Y.Z or vX.Y.Z-rc.N'
  done

  stub_cmd gh "case \"\$*\" in
'api repos/birdtable/skein/commits/refs/tags/v1.4.0 --jq .sha') echo $sha ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  tagged v1.4.0 $sha
  want_exit 0
  want_says "release-tag: v1.4.0 is at $sha"
  tagged v1.4.0 1111111111111111111111111111111111111111
  want_exit 1
  want_says "the tag v1.4.0 is at $sha, not at the tag-sha 1111111111111111111111111111111111111111"
  tagged v1.9.9 $sha
  want_exit 1
  want_says 'GitHub names no commit for the tag v1.9.9'
  tagged '' $sha
  want_exit 0

  stub_cmd task 'echo "VERSION=${VERSION-unset}" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=release "JOB=extra-check release ubuntu-latest" "CALLS=$work/calls" VERSION=v1.4.0
  want_exit 0
  grep -qx 'VERSION=v1.4.0' "$work/calls" || fail "task: want VERSION=v1.4.0, got '$(cat "$work/calls")'"
  rm -f "$work/calls"
  run go-lib/extra-check.sh TASK=release "JOB=extra-check release ubuntu-latest" "CALLS=$work/calls" VERSION=
  want_exit 0
  grep -qx 'VERSION=unset' "$work/calls" || fail "task: want no VERSION when it is empty, got '$(cat "$work/calls")'"
  grep -qF 'VERSION: ${{ needs.proof.outputs.version }}' "$CI/.github/workflows/go-release-proof.yml" ||
    fail "go-release-proof.yml: the extra-check job does not give the task the plan's version"
}
break_file=go-lib/release-tag.sh
break_from='[ "$at" = "$SHA" ] ||'
break_to='true ||'
