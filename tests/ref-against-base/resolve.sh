# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# inputs.sh, resolving: the ref and the base each become the one commit gh api names, written to
# GITHUB_OUTPUT as ref-sha and base-sha; a ref gh cannot find, or an answer that is not one 40-hex
# commit, is refused, and no sha is written for it.
inputs() { # $@ NAME=value over a plain call
  run ref-against-base/inputs.sh 'COMMAND=go test ./...' 'MARKER=^budget:$' END= REF=feature/x BASE=main \
    TITLE=budget NAME=budget FIXTURES_KEY= FIXTURES_HASH= GO_VERSION_FILE= REPO=birdtable/skein GH_TOKEN=x "$@"
}
check() {
  stub_cmd gh 'case "$*" in
  "api repos/birdtable/skein/commits/feature/x --jq .sha") echo 1111111111111111111111111111111111111111 ;;
  "api repos/birdtable/skein/commits/main --jq .sha") echo 2222222222222222222222222222222222222222 ;;
  "api repos/birdtable/skein/commits/short --jq .sha") echo deadbeef ;;
  "api repos/birdtable/skein/commits/two --jq .sha") printf "%s\n%s\n" 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222 ;;
  *) echo "gh: HTTP 422: No commit found for SHA: $*" >&2; exit 1 ;;
  esac'
  inputs
  want_exit 0
  want_out ref-sha 1111111111111111111111111111111111111111
  want_out base-sha 2222222222222222222222222222222222222222
  want_says 'ref: feature/x at 1111111111111111111111111111111111111111'

  inputs BASE=gone
  want_exit 1
  want_says "::error title=ref-against-base::base 'gone' names no commit of birdtable/skein"
  want_out base-sha '<unset>'
  for bad in short two; do
    inputs "REF=$bad"
    want_exit 1
    want_says "::error title=ref-against-base::ref '$bad' names no single commit of birdtable/skein"
    want_out ref-sha '<unset>'
  done
  inputs REPO='a b/c'
  want_exit 1
  want_says 'no repository to read'
}
break_file=ref-against-base/inputs.sh
break_from='[[ $sha =~ ^[0-9a-f]{40}$ ]]'
break_to='[[ -n $sha ]]'
