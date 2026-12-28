#!/usr/bin/env bash
# tag-push-records: tag-push.yml's records-pr job, in two steps, named by $1 or STEP. Its page:
# docs/tag-push.md.
#
#   hold   no token: the records folder's digest is the one make named, it holds each file RECORDS
#          names and no other, each a regular file at a path inside the repository.
#   pr     with the token: a new branch release-records/<first tag> off the checkout (the default
#          branch's head) holds the records and one commit; it is pushed as that branch alone (the
#          branch is refused if the remote has it, or is the default branch), and gh opens a pull
#          request from it to the default branch with PR_TITLE. The default branch is never pushed.
#          When GitHub refuses that one because no workflow may open a pull request there, the step is
#          green with a warning, and the summary holds the link that opens it by hand.
#          Out: url (empty then).
#
# In (environment): RECORDS, RECORDS_DIR, DEFAULT_BRANCH, TAGS (hold; the tags pushed, JSON), FIRST_TAG,
# RECORDS_DIGEST (hold); GH_TOKEN, REPO, SOURCE, PR_TITLE (pr); REMOTE (origin when unset).
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB=records-pr

: "${RECORDS_DIR:?}" "${DEFAULT_BRANCH:?}" "${FIRST_TAG:?}"
remote=${REMOTE:-origin}
tag_ok "$FIRST_TAG" || refuse "the first tag '$FIRST_TAG' is not a plain tag name"
branch="release-records/$FIRST_TAG"
git check-ref-format "refs/heads/$branch" || refuse "'$branch' is not a branch name"
git check-ref-format "refs/heads/$DEFAULT_BRANCH" || refuse "the default branch '$DEFAULT_BRANCH' is not a branch name"
[ "$branch" != "$DEFAULT_BRANCH" ] || refuse "the records branch is the default branch, $DEFAULT_BRANCH: the default branch is never pushed"

step=${1:-${STEP:-}}
case $step in
hold)
  : "${RECORDS_DIGEST:?}"
  if [ -n "${TAGS:-}" ]; then
    jq -e --arg t "$FIRST_TAG" 'index($t) != null' <<<"$TAGS" >/dev/null 2>&1 || refuse "the first tag $FIRST_TAG is not among the tags pushed: ${TAGS}"
  fi
  dir_digest "$RECORDS_DIR"
  [ "$digest" = "$RECORDS_DIGEST" ] || refuse "the records' digest is $digest, not $RECORDS_DIGEST, the one make named: the artifact is not the one make made"
  want=$(lines "${RECORDS:-}" | LC_ALL=C sort)
  [ -n "$want" ] || refuse "records names no file"
  got=$(cd "$RECORDS_DIR" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
  [ "$got" = "$want" ] || refuse "the records artifact holds '$(tr '\n' ' ' <<<"$got")', not the files the caller named: $(tr '\n' ' ' <<<"$want")"
  while IFS= read -r p; do
    rel_ok "$p" || refuse "the records path '$p' is not a path inside the repository"
  done <<<"$want"
  echo "tag-push: $(wc -l <<<"$want" | tr -d ' ') records held to digest $digest"
  ;;
pr)
  : "${REPO:?}" "${SOURCE:?}" "${PR_TITLE:?}"
  listed=$(gitauth ls-remote --heads "$remote" "refs/heads/$branch") || refuse "git ls-remote $remote failed"
  [ -z "$listed" ] || refuse "the branch $branch already exists on the remote: a records branch is made once, per first tag"
  git checkout -q -b "$branch" || refuse "no branch $branch could be made"
  add=()
  while IFS= read -r p; do
    rel_ok "$p" || refuse "the records path '$p' is not a path inside the repository"
    [ -f "$RECORDS_DIR/$p" ] && [ ! -L "$RECORDS_DIR/$p" ] || refuse "the records artifact holds no file $p"
    mkdir -p "$(dirname "$p")"
    cp "$RECORDS_DIR/$p" "$p"
    add+=("$p")
  done < <(lines "${RECORDS:-}")
  git add -- "${add[@]}"
  git diff --cached --quiet && refuse "the records change nothing on $DEFAULT_BRANCH: no pull request to open"
  git -c user.name='github-actions[bot]' -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit -q -m "Release records for $FIRST_TAG" -m "Written by the tasks of a tag-push run, at source $SOURCE." || refuse "the commit failed"
  errs=$(mktemp) || refuse "no file for gh's error could be made"
  # With no low speed limit, as tag-push-push.sh pushes the tags.
  GIT_HTTP_LOW_SPEED_LIMIT=0 gitauth push "$remote" "refs/heads/$branch:refs/heads/$branch" || refuse "git push of $branch failed"
  url=$(gh pr create --repo "$REPO" --base "$DEFAULT_BRANCH" --head "$branch" --title "$PR_TITLE" \
    --body "The source records of $FIRST_TAG, written by the tasks of a tag-push run at $SOURCE." 2>"$errs")
  made=$?
  said=$(cat "$errs")
  rm -f "$errs"
  [ -z "$said" ] || printf '%s\n' "$said" >&2
  if [ "$made" != 0 ]; then
    # All gh wrote has to be this one line: gh's other errors can quote the title, which is the caller's text.
    refused='pull request create failed: GraphQL: GitHub Actions is not permitted to create or approve pull requests (createPullRequest)'
    [ "$said" = "$refused" ] || refuse "gh pr create failed: the branch $branch is pushed"
    link="https://github.com/$REPO/pull/new/$branch"
    echo "::warning title=go-lib::tag-push: $JOB: no workflow may open a pull request in $REPO: the branch $branch is pushed, open its pull request by hand: $link"
    summary "tag-push: records of $FIRST_TAG on $branch, with no pull request yet: no workflow may open one in $REPO. Open it by hand: $link"
    out url ''
    exit 0
  fi
  echo "tag-push: $branch pushed; pull request $url"
  summary "tag-push: records of $FIRST_TAG on $branch: $url"
  out url "$url"
  ;;
*)
  refuse "no step '$step': hold or pr"
  ;;
esac
