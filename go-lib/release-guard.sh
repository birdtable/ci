#!/usr/bin/env bash
# release-guard: go-release.yml's guard, in two steps, named by $1 or STEP. Its page:
# docs/go-release.md.
#
#   tag    asks GitHub for the tag, so a private repository needs no credential in git: refuses a
#          tag that is not vX.Y.Z or vX.Y.Z-rc.N (a test tag adds -ci-test or -ci-test.N), or that is
#          lightweight, and names its commit. publish is true only when the run is on the tag itself
#          (REF_TYPE tag, REF_NAME the tag): a run on a branch builds and proves, and publishes nothing.
#          In: TAG, REPO, GH_TOKEN, REF_TYPE, REF_NAME. Out: sha, version, mode (release or test),
#          prerelease, publish.
#   notes  at the tag's commit, which validate-sha checked out on main: refuses a version with no
#          <notes-dir>/<version>.md, with notes that are only a heading, or that is not the latest
#          version the notes folder holds.
#          In: VERSION, NOTES_DIR. Out: nothing.
#
# Each refusal names its reason, and the job stops before anything is built.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release: guard: refused: $*"; }

# semkey prints a sort key of vX.Y.Z or vX.Y.Z-rc.N, where a release sorts after its candidates;
# nothing for any other name.
semkey() {
  [[ $1 =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)(-rc\.([0-9]+))?$ ]] || return 0
  local rc=999999999
  [ -z "${BASH_REMATCH[4]}" ] || rc=${BASH_REMATCH[5]}
  printf '%09d.%09d.%09d.%09d\n' "$((10#${BASH_REMATCH[1]}))" "$((10#${BASH_REMATCH[2]}))" "$((10#${BASH_REMATCH[3]}))" "$((10#$rc))"
}

step=${1:-${STEP:-}}
case $step in
tag)
  mode=release
  ver=$TAG
  case $TAG in *-ci-test | *-ci-test.*)
    mode='test'
    ver=${TAG%%-ci-test*}
    ;;
  esac
  [[ $ver =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] && [[ ${TAG#"$ver"} =~ ^(-ci-test(\.[0-9]+)?)?$ ]] ||
    refuse "$TAG is not vX.Y.Z or vX.Y.Z-rc.N (a test tag: vX.Y.Z-ci-test)"
  prerelease=false
  case $ver in *-rc.*) prerelease=true ;; esac
  ref=$(gh api "repos/$REPO/git/ref/tags/$TAG" 2>&1) || refuse "GitHub has no tag $TAG in $REPO: $ref"
  type=$(jq -r '.object.type // empty' <<<"$ref" 2>/dev/null)
  [ "$type" = tag ] || refuse "$TAG is a lightweight tag: a release is an annotated tag (git tag -a)"
  sha=$(gh api "repos/$REPO/commits/refs/tags/$TAG" --jq .sha 2>&1) || refuse "GitHub names no commit for $TAG: $sha"
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || refuse "GitHub names no commit for $TAG: '$sha'"
  out sha "$sha"
  out version "$ver"
  out mode "$mode"
  out prerelease "$prerelease"
  echo "guard: $TAG is the $mode of $ver at $sha; pre-release $prerelease"
  if [ "${REF_TYPE:-}" = tag ] && [ "${REF_NAME:-}" = "$TAG" ]; then
    out publish true
    echo "guard: the run is on the tag $TAG: publish runs once every job before it is green"
  else
    on="${REF_TYPE:+$REF_TYPE }${REF_NAME:-}"
    out publish false
    echo "guard: the run is on ${on:-no ref}, not on the tag $TAG: publish is skipped; the run builds and proves"
    summary "guard: the run is on ${on:-no ref}, not on the tag $TAG: publish is skipped"
  fi
  ;;
notes)
  f=$NOTES_DIR/$VERSION.md
  [ -f "$f" ] || refuse "no change notes for $VERSION: $f"
  body=$(sed '1{/^## /d;}' "$f" | tr -d '[:space:]')
  [ -n "$body" ] || refuse "$f holds no notes under its heading"
  want=$(semkey "$VERSION")
  latest=$VERSION
  for n in "$NOTES_DIR"/v*.md; do
    [ -f "$n" ] || continue
    v=$(basename "$n" .md)
    k=$(semkey "$v")
    [ -n "$k" ] || continue
    if [[ $k > $want ]]; then
      want=$k
      latest=$v
    fi
  done
  [ "$latest" = "$VERSION" ] || refuse "$latest is later than $VERSION in $NOTES_DIR: release the latest version's notes"
  echo "guard: $f holds $VERSION's notes, the latest in $NOTES_DIR"
  ;;
*)
  red "go-release: guard: no step '$step': tag or notes"
  ;;
esac
