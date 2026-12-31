# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-guard.sh: sign is true only where attest is set and the run is on a release's own tag, a candidate's
# with it. A dry run, a test tag and a run that is not on the tag sign nothing, and the log says why; with
# attest off sign is false and nothing is said of it.
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
tag() { # $1 the tag, $2 attest, $3 the ref's name
  run go-lib/release-guard.sh STEP=tag "TAG=$1" REPO=birdtable/skein GH_TOKEN=t REF_TYPE=tag "REF_NAME=${3:-$1}" "ATTEST=$2"
}
check() {
  stub_cmd gh "case \"\$*\" in
'api repos/birdtable/skein/git/ref/tags/'*) echo '{\"ref\":\"refs/tags/x\",\"object\":{\"type\":\"tag\",\"sha\":\"1111111111111111111111111111111111111111\"}}' ;;
'api repos/birdtable/skein/commits/refs/tags/'*' --jq .sha') echo $sha ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  local t
  for t in v1.4.0 v1.5.0-rc.1; do
    tag "$t" true
    want_exit 0
    want_out publish true
    want_out sign true
    want_says "guard: attest is set: sign signs the release's files before publish"
    want_not_says 'nothing is signed'
  done

  tag v1.4.0-ci-test true
  want_exit 0
  want_out publish true
  want_out sign false
  want_says 'guard: attest is set, but v1.4.0-ci-test is a test tag: nothing is signed'
  tag v1.4.0 true v1.3.0
  want_exit 0
  want_out publish false
  want_out sign false
  want_says 'guard: attest is set, but the run is not on the tag v1.4.0: nothing is signed'
  run go-lib/release-guard.sh STEP=dry-run "GIT_SHA=$sha" ATTEST=true
  want_exit 0
  want_out publish false
  want_out sign false
  want_says 'guard: attest is set, but this is a dry run: nothing is signed'

  tag v1.4.0 false
  want_exit 0
  want_out publish true
  want_out sign false
  want_not_says 'attest'
  run go-lib/release-guard.sh STEP=dry-run "GIT_SHA=$sha" ATTEST=false
  want_exit 0
  want_out sign false
  want_not_says 'attest'
}
break_file=go-lib/release-guard.sh
break_from='if [ "$mode" != release ]; then'
break_to='if false; then'
