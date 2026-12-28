# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A module's tag, its folder before the version, passes the plan whole, release-tag.sh finds it and an
# extra-check task gets it as VERSION. A folder alone, a version with no v or of two numbers, a line
# break and a space are refused.
# shellcheck source=tests/release-proof/tag-common.sh
. "$suite_dir/tag-common.sh"
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
check() {
  local tag bad
  for tag in ordered/v0.1.0 tools/x/v1.2.0 tools/x/v1.2.0-rc.3; do
    plan "TAG=$tag"
    want_exit 0
    want_out version "$tag"
  done
  for bad in ordered/ ordered/1.0.0 ordered/v1.0 $'ordered/v1.0.0\nx' $'x\nordered/v1.0.0' 'ordered/v1.0.0 ' 'or dered/v1.0.0'; do
    plan "TAG=$bad"
    want_exit 1
    want_says 'go-release-proof: refused: tag is not empty'
  done
  stub_cmd gh "case \"\$*\" in
'api repos/birdtable/skein/commits/refs/tags/ordered/v0.1.0 --jq .sha') echo $sha ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  run go-lib/release-tag.sh TAG=ordered/v0.1.0 "SHA=$sha" REPO=birdtable/skein GH_TOKEN=t
  want_exit 0
  want_says "release-tag: ordered/v0.1.0 is at $sha"
  stub_cmd task 'echo "VERSION=${VERSION-unset}" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=release "JOB=extra-check release ubuntu-latest" "CALLS=$work/calls" VERSION=ordered/v0.1.0
  want_exit 0
  grep -qx 'VERSION=ordered/v0.1.0' "$work/calls" || fail "task: want VERSION=ordered/v0.1.0, got '$(cat "$work/calls")'"
}
break_file=go-lib/release-plan.sh
break_from='($TAG =~ ^([A-Za-z0-9._-]+/)*v'
break_to='($TAG =~ ^v'
