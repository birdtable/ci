# shellcheck shell=bash disable=SC2034,SC2120,SC2154
# What the npm-release cases share: GitHub's recorded answers, and one function for each step.
sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
other=9d2c4b6a8f0e1d3c5b7a9f8e6d4c2b0a1f3e5d7c
public='{"tag_name":"v1.4.0","draft":false,"prerelease":false}'

# answers puts a gh on the PATH that writes each call to $stub/calls. v1.3.9 is a lightweight tag, any
# other an annotated one, each at $sha. The release of a tag is $1; with none, GitHub has no release.
answers() {
  local release="echo 'gh: Not Found (HTTP 404)' >&2; exit 1"
  [ -z "${1:-}" ] || release="echo '$1'"
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'
case \"\$*\" in
'api repos/birdtable/skein/git/ref/tags/v1.3.9')
  echo '{\"object\":{\"type\":\"commit\",\"sha\":\"$sha\"}}' ;;
'api repos/birdtable/skein/git/ref/tags/'*)
  echo '{\"object\":{\"type\":\"tag\",\"sha\":\"1111111111111111111111111111111111111111\"}}' ;;
'api repos/birdtable/skein/commits/refs/tags/'*' --jq .sha') echo $sha ;;
'api repos/birdtable/skein/releases/tags/'*) $release ;;
*) echo \"no answer for \$*\" >&2; exit 1 ;;
esac"
}

# guard runs guard for the tag $1 with good inputs, on that tag and at its commit; $2... are the
# NAME=value pairs that differ.
guard() {
  local tag=$1
  shift
  run go-lib/npm-release.sh STEP=guard "TAG=$tag" 'PACK_COMMAND=bash pack.sh' 'PUBLISH_COMMAND=bash publish.sh' \
    ARCHIVES=npm-archives ENVIRONMENT=npm DRY_RUN=false REPO=birdtable/skein GH_TOKEN=t REF_TYPE=tag \
    "REF_NAME=$tag" "GIT_SHA=$sha" "$@"
}

# pack runs pack with the command $1, each time in a RUNNER_TEMP of its own.
tries=0
pack() {
  tries=$((tries + 1))
  out_dir=${out_dir%.try*}.try$tries
  run go-lib/npm-release.sh STEP=pack "PACK_COMMAND=$1" ARCHIVES=npm-archives
}

# take is publish's hand-over: the archive's zip in $2 (down), held to the digest $1 and unpacked to $3 (held).
take() {
  run go-lib/release-artifacts.sh STEP=one NAME=npm-release-npm-archives "DIGEST=$1" "FROM=${2:-down}" "TO=${3:-held}"
}

# refused wants the step red for the reason $1, with no output that lets a job run.
refused() {
  want_exit 1
  want_says "::error title=go-lib::npm-release: $1"
  want_out pack '<unset>'
  want_out publish '<unset>'
}
no_calls() { [ ! -s "$stub/calls" ] || fail "guard asked GitHub: $(tr '\n' '|' <"$stub/calls")"; }
