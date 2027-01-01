#!/usr/bin/env bash
# npm-release: npm-release.yml's own steps, one for each of its jobs, named by $1 or
# STEP. Its page: docs/npm-release.md.
#
#   guard    the inputs first, with no call to GitHub: refuses a command or an environment that is empty, an
#            archives that is not one plain folder name or is one birdtable/ci's own files take, a tag that is
#            not a release's (release-tag-lib.sh), and no tag where dry-run is not true. Then:
#            a dry run takes the run's own commit and asks GitHub nothing: pack true, publish false;
#            a release candidate or a -ci-test tag ends green, and asks GitHub nothing: both false;
#            any other tag must be the one the run is on, be annotated, name the run's own commit, and have a
#            GitHub release that is neither a draft nor a prerelease: both true.
#            In: TAG, PACK_COMMAND, PUBLISH_COMMAND, ARCHIVES, ENVIRONMENT, DRY_RUN, REPO, GH_TOKEN,
#            REF_TYPE, REF_NAME, GIT_SHA. Out: sha, pack, publish.
#   pack     runs the caller's PACK_COMMAND in the working directory, the tag's checkout, then refuses unless
#            $RUNNER_TEMP/<ARCHIVES> is a folder that holds a .tgz file, and nothing in it is other than a file
#            or a folder. That folder must not be there before the command.
#            In: PACK_COMMAND, ARCHIVES, RUNNER_TEMP. Out: nothing.
#   publish  runs the caller's PUBLISH_COMMAND in the working directory.
#            In: PUBLISH_COMMAND. Out: nothing.
#
# Each refusal names its reason, and the job stops there.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/release-tag-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/release-tag-lib.sh"

step=${1:-${STEP:-}}
refuse() { red "npm-release: $step: refused: $*"; }

# shown prints a text as printable ASCII, cut at 200 characters.
shown() { printf '%s' "$1" | LC_ALL=C tr -c ' -~' '?' | cut -c1-200; }

# filled is true of a text with anything in it but spaces.
filled() { [[ $1 =~ [^[:space:]] ]]; }

case $step in
guard)
  filled "${PACK_COMMAND:-}" || refuse "pack-command is empty"
  filled "${PUBLISH_COMMAND:-}" || refuse "publish-command is empty"
  filled "${ENVIRONMENT:-}" || refuse "environment is empty: publish would run in no environment"
  archives=${ARCHIVES:-}
  LC_ALL=C
  [[ $archives =~ ^[A-Za-z0-9._-]+$ ]] || refuse "archives is '$(shown "$archives")', not one folder name of [A-Za-z0-9._-]"
  case $archives in
  . | ..) refuse "archives is '$archives', not a folder of its own" ;;
  birdtable-ci | artifacts | api-calls | api-calls-out) refuse "archives is '$archives', a folder birdtable/ci's own files take" ;;
  esac
  case ${DRY_RUN:-} in
  true | false) ;;
  *) refuse "dry-run is '$(shown "${DRY_RUN:-}")', neither true nor false" ;;
  esac
  [ -n "${TAG:-}" ] || [ "$DRY_RUN" = true ] || refuse "no tag is named, and dry-run is not true"
  [ -z "${TAG:-}" ] || tag_form "$TAG"
  [[ ${GIT_SHA:-} =~ ^[0-9a-f]{40}$ ]] || refuse "the run names no commit: GIT_SHA is '$(shown "${GIT_SHA:-}")'"

  if [ "$DRY_RUN" = true ]; then
    out sha "$GIT_SHA"
    out pack true
    out publish false
    echo "guard: a dry run of $GIT_SHA: it packs, and publishes nothing"
    summary "npm-release: a dry run: it packs, and publish is skipped"
    exit 0
  fi
  if [ "$mode" = test ] || [ "$prerelease" = true ]; then
    kind='a release candidate'
    [ "$mode" != test ] || kind='a test tag'
    out sha "$GIT_SHA"
    out pack false
    out publish false
    echo "guard: $TAG is $kind: nothing is packed and nothing is published"
    summary "npm-release: $TAG is $kind: nothing is packed and nothing is published"
    exit 0
  fi

  if [ "${REF_TYPE:-}" != tag ] || [ "${REF_NAME:-}" != "$TAG" ]; then
    on="${REF_TYPE:+$REF_TYPE }${REF_NAME:-}"
    refuse "the run is on $(shown "${on:-no ref}"), not on the tag $TAG: run it on the tag"
  fi
  tag_commit "$REPO" "$TAG"
  [ "$sha" = "$GIT_SHA" ] || refuse "$TAG is at $sha, and the run is at $GIT_SHA: the tag was moved, or the run is not its own"

  err=$(mktemp) || refuse "no temporary file"
  if ! release=$(gh api "repos/$REPO/releases/tags/$TAG" 2>"$err"); then
    said=$(shown "$(cat "$err")")
    case $said in
    *'HTTP 404'*) refuse "GitHub shows no release of $TAG in $REPO: there is none, or it is a draft, which a token that only reads does not find by its tag" ;;
    *) refuse "GitHub did not answer for the release of $TAG: $said" ;;
    esac
  fi
  held() { jq -e --arg tag "$TAG" "$1" >/dev/null 2>&1 <<<"$release"; }
  # shellcheck disable=SC2016 # $tag is the variable of jq.
  held '.tag_name == $tag' || refuse "GitHub's answer is not the release of $TAG"
  held '.draft == false' || refuse "the release of $TAG is a draft: publish it first"
  held '.prerelease == false' || refuse "the release of $TAG is marked a prerelease: its packages are not published"
  out sha "$sha"
  out pack true
  out publish true
  echo "guard: $TAG is released, at the run's own commit $sha"
  ;;

pack)
  dir=${RUNNER_TEMP:?}/${ARCHIVES:?}
  [ ! -e "$dir" ] && [ ! -L "$dir" ] || refuse "\$RUNNER_TEMP/$ARCHIVES is there before pack-command: name another archives"
  rc=0
  bash -euo pipefail -c "$PACK_COMMAND" || rc=$?
  [ "$rc" = 0 ] || refuse "pack-command exited $rc"
  [ -d "$dir" ] && [ ! -L "$dir" ] || refuse "pack-command made no folder \$RUNNER_TEMP/$ARCHIVES"
  other=$(find "$dir" ! -type f ! -type d) || refuse "\$RUNNER_TEMP/$ARCHIVES cannot be read"
  [ -z "$other" ] || refuse "\$RUNNER_TEMP/$ARCHIVES holds what is neither a file nor a folder: $(shown "${other#"$dir/"}")"
  packed=$(find "$dir" -type f -name '*.tgz') || refuse "\$RUNNER_TEMP/$ARCHIVES cannot be read"
  [ -n "$packed" ] || refuse "\$RUNNER_TEMP/$ARCHIVES holds no .tgz file"
  while IFS= read -r f; do echo "pack: $(shown "${f#"$dir/"}")"; done <<<"$packed"
  ;;

publish)
  rc=0
  bash -euo pipefail -c "$PUBLISH_COMMAND" || rc=$?
  [ "$rc" = 0 ] || refuse "publish-command exited $rc: what it published before that stays published"
  echo "publish: publish-command is done"
  ;;

*) refuse "npm-release.sh takes guard, pack or publish" ;;
esac
