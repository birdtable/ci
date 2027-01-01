# shellcheck shell=bash
# release-tag-lib: how a release's tag is read, the same in go-release.yml's guard (release-guard.sh) and
# npm-release.yml's (npm-release.sh). Each sources this file, and has a refuse of its own, which names its
# workflow and ends the script. Their pages: docs/go-release.md and docs/npm-release.md.

# tag_form refuses a tag, $1, that is not vX.Y.Z or vX.Y.Z-rc.N (a test tag adds -ci-test or -ci-test.N), and
# sets mode (release or test), ver (the tag with no -ci-test) and prerelease (true for a -rc.N). It asks
# GitHub nothing.
# shellcheck disable=SC2034 # the script that sources this file reads the three
tag_form() {
  mode=release
  ver=$1
  case $1 in *-ci-test | *-ci-test.*)
    mode='test'
    ver=${1%%-ci-test*}
    ;;
  esac
  [[ $ver =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] && [[ ${1#"$ver"} =~ ^(-ci-test(\.[0-9]+)?)?$ ]] ||
    refuse "$1 is not vX.Y.Z or vX.Y.Z-rc.N (a test tag: vX.Y.Z-ci-test)"
  prerelease=false
  case $ver in *-rc.*) prerelease=true ;; esac
}

# tag_commit asks GitHub for the tag $2 of the repository $1, refuses one that is not there or is
# lightweight, and sets sha, the commit it names.
tag_commit() {
  local ref type
  ref=$(gh api "repos/$1/git/ref/tags/$2" 2>&1) || refuse "GitHub has no tag $2 in $1: $ref"
  type=$(jq -r '.object.type // empty' <<<"$ref" 2>/dev/null)
  [ "$type" = tag ] || refuse "$2 is a lightweight tag: a release is an annotated tag (git tag -a)"
  sha=$(gh api "repos/$1/commits/refs/tags/$2" --jq .sha 2>&1) || refuse "GitHub names no commit for $2: $sha"
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || refuse "GitHub names no commit for $2: '$sha'"
}
