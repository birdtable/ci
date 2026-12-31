#!/usr/bin/env bash
# release-guard: go-release.yml's guard, in four steps, named by $1 or STEP. Its page:
# docs/go-release.md.
#
#   tag    asks GitHub for the tag, so a private repository needs no credential in git: refuses a
#          tag that is not vX.Y.Z or vX.Y.Z-rc.N (a test tag adds -ci-test or -ci-test.N), or that is
#          lightweight, and names its commit. publish is true only when the run is on the tag itself
#          (REF_TYPE tag, REF_NAME the tag): a run on a branch builds and proves, and publishes nothing.
#          sign is true only when publish is, the tag is a release's and ATTEST is true; with ATTEST
#          true and nothing to sign, a line says why.
#          In: TAG, REPO, GH_TOKEN, REF_TYPE, REF_NAME, ATTEST. Out: sha, version, mode (release or
#          test), prerelease, publish, sign.
#   dry-run
#          a dry run's stand-in for tag: no tag and no GitHub call. The commit is the run's own
#          (GIT_SHA), the version 0.0.0-dry.<its first 7 characters>, the mode dry-run, publish and
#          sign false.
#          In: GIT_SHA, ATTEST. Out: sha, version, mode, prerelease, publish, sign.
#   notes  at the tag's commit, which validate-sha checked out on main: refuses a version with no
#          <notes-dir>/<version>.md, with notes that are only a heading, or that is not the latest
#          version the notes folder holds.
#          In: VERSION, NOTES_DIR. Out: nothing.
#   notes-command
#          before notes, at the tag's commit: runs the caller's NOTES_COMMAND (with VERSION and
#          NOTES_DIR), which may write <notes-dir>/<version>.md and nothing else. Refuses a checkout
#          that is not clean before it, a non-zero exit, a HEAD it moved, any change to go-lib's own
#          checkout at CI_DIR, any other file of the tag's checkout it wrote, changed or removed
#          (ignored files too), and notes left a symbolic link.
#          In: VERSION, NOTES_DIR, NOTES_COMMAND, CI_DIR. Out: nothing.
#
# Each refusal names its reason, and the job stops before anything is built.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/release-tag-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/release-tag-lib.sh"

refuse() { red "go-release: guard: refused: $*"; }

# shown prints a path as printable ASCII, cut at 200 characters.
shown() { printf '%s' "$1" | LC_ALL=C tr -c ' -~' '?' | cut -c1-200; }

# tidy prints a path inside the repository as git status names it: no ./ and no doubled /.
tidy() {
  local p=$1
  while [[ $p == ./* ]]; do p=${p#./}; done
  while [[ $p == *//* ]]; do p=${p//\/\//\/}; done
  while [[ $p == */./* ]]; do p=${p//\/.\//\/}; done
  printf '%s' "$p"
}

# tree_state prints what a checkout holds: its HEAD; every name in it but .git's; each file's
# content hash; and each symbolic link's target. Two prints differ when anything in it changed.
tree_state() { # $1 a checkout
  local names
  names=$(cd "$1" && find . -path ./.git -prune -o -print | LC_ALL=C sort)
  git -C "$1" rev-parse HEAD 2>/dev/null
  printf '%s\n' "$names"
  (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | git hash-object --stdin-paths)
  (cd "$1" && find . -path ./.git -prune -o -type l -print | LC_ALL=C sort | while IFS= read -r l; do readlink "$l"; done)
}

# semkey prints a sort key of vX.Y.Z or vX.Y.Z-rc.N, where a release sorts after its candidates;
# nothing for any other name.
semkey() {
  [[ $1 =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)(-rc\.([0-9]+))?$ ]] || return 0
  local rc=999999999
  [ -z "${BASH_REMATCH[4]}" ] || rc=${BASH_REMATCH[5]}
  printf '%09d.%09d.%09d.%09d\n' "$((10#${BASH_REMATCH[1]}))" "$((10#${BASH_REMATCH[2]}))" "$((10#${BASH_REMATCH[3]}))" "$((10#$rc))"
}

# unsigned gives sign false and, where the caller asked for a signature, says why there is none: $1.
unsigned() {
  out sign false
  [ "${ATTEST:-false}" != true ] || echo "guard: attest is set, but $1: nothing is signed"
}

step=${1:-${STEP:-}}
case $step in
dry-run)
  [[ ${GIT_SHA:-} =~ ^[0-9a-f]{40}$ ]] || refuse "a dry run has no commit: GIT_SHA is '${GIT_SHA:-}'"
  out sha "$GIT_SHA"
  out version "0.0.0-dry.${GIT_SHA:0:7}"
  out mode dry-run
  out prerelease false
  out publish false
  unsigned "this is a dry run"
  echo "guard: a dry run of $GIT_SHA as 0.0.0-dry.${GIT_SHA:0:7}: it builds and proves, and publishes nothing"
  summary "guard: a dry run: publish is skipped"
  ;;
tag)
  tag_form "$TAG"
  tag_commit "$REPO" "$TAG"
  out sha "$sha"
  out version "$ver"
  out mode "$mode"
  out prerelease "$prerelease"
  echo "guard: $TAG is the $mode of $ver at $sha; pre-release $prerelease"
  if [ "${REF_TYPE:-}" = tag ] && [ "${REF_NAME:-}" = "$TAG" ]; then
    out publish true
    echo "guard: the run is on the tag $TAG: publish runs once every job before it is green"
    if [ "$mode" != release ]; then
      unsigned "$TAG is a test tag"
    elif [ "${ATTEST:-false}" = true ]; then
      out sign true
      echo "guard: attest is set: sign signs the release's files before publish"
    else
      unsigned ""
    fi
  else
    on="${REF_TYPE:+$REF_TYPE }${REF_NAME:-}"
    out publish false
    echo "guard: the run is on ${on:-no ref}, not on the tag $TAG: publish is skipped; the run builds and proves"
    unsigned "the run is not on the tag $TAG"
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
notes-command)
  # Run in the tag's checkout, before notes. Its one write is <notes-dir>/<version>.md: the tree
  # (tracked, untracked and ignored files), its HEAD and go-lib's own checkout are read before and
  # after, and any other change is red, since notes and every job after it lean on them.
  want=$(tidy "$NOTES_DIR/$VERSION.md")
  [ -d "${CI_DIR:-}" ] || red "go-release: guard: go-lib's own checkout is not at '${CI_DIR:-}'"
  head=$(git rev-parse HEAD 2>/dev/null) || refuse "notes-command runs in the tag's checkout, and $PWD is no git checkout"
  ci_before=$(tree_state "$CI_DIR")
  before=$(git status --porcelain=v1 -z --untracked-files=all --ignored | tr '\0' '\n')
  [ -z "$before" ] || refuse "the tag's checkout is not clean before notes-command: $(printf '%s' "$before" | head -3 | tr '\n' ' ')"
  rc=0
  env VERSION="$VERSION" NOTES_DIR="$NOTES_DIR" bash -euo pipefail -c "$NOTES_COMMAND" || rc=$?
  [ "$rc" = 0 ] || refuse "notes-command exited $rc: it writes $want, or the release stops"
  [ "$(git rev-parse HEAD 2>/dev/null)" = "$head" ] || refuse "notes-command moved HEAD off the tag's commit $head"
  [ "$(tree_state "$CI_DIR")" = "$ci_before" ] || refuse "notes-command changed go-lib's own checkout at $CI_DIR"
  wrote=false
  while IFS= read -r -d '' entry; do
    xy=${entry:0:2} path=${entry:3}
    if [ "$path" = "$want" ] && { [ "$xy" = '??' ] || [ "$xy" = ' M' ]; }; then
      wrote=true
      continue
    fi
    refuse "notes-command wrote $(shown "$path") ($xy): it may write $want alone"
  done < <(git status --porcelain=v1 -z --untracked-files=all --ignored)
  [ ! -L "$want" ] || refuse "notes-command left $want a symbolic link: the notes are a file"
  if [ "$wrote" = true ]; then
    echo "guard: notes-command wrote $want and nothing else"
  else
    echo "guard: notes-command left $want as the tag's commit holds it, and wrote nothing else"
  fi
  ;;
*)
  red "go-release: guard: no step '$step': tag, dry-run, notes-command or notes"
  ;;
esac
