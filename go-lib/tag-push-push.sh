#!/usr/bin/env bash
# tag-push-push: tag-push.yml's push job, the one that writes tags, in two steps, named by $1 or STEP.
# Its page: docs/tag-push.md.
#
#   hold   before anything is written, and with no token: the checkout is at SOURCE; the bundle folder's
#          digest is the one make named and it holds the bundle alone; the tags are plain names, none
#          twice, and the bundle holds exactly those refs; none exists in the clone already; they are
#          unbundled, and each one's commit is SOURCE or a descendant of it.
#   push   with the token: git ls-remote refuses a tag the remote has, then `git push --atomic` of
#          refs/tags/<tag>:refs/tags/<tag> for each tag, with no force and no branch; each is read back
#          from the remote at the object that was pushed. Out: tags (a JSON list).
#
# In (environment): SOURCE, TAGS (make's JSON list), BUNDLE_DIR, BUNDLE_DIGEST (hold); GH_TOKEN, REMOTE
# (origin when unset) (push).
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB=push

: "${SOURCE:?}"
remote=${REMOTE:-origin}
tags=()
while IFS= read -r t; do tags+=("$t"); done < <(jq -r '.[]?' <<<"${TAGS:-}" 2>/dev/null)
[ "${#tags[@]}" -gt 0 ] || refuse "make named no tags: '${TAGS:-}'"
seen=$nl
for t in "${tags[@]}"; do
  tag_ok "$t" || refuse "the tag '$t' is not a plain tag name"
  case $seen in *"$nl$t$nl"*) refuse "the tag $t is named twice" ;; esac
  seen+="$t$nl"
done

step=${1:-${STEP:-}}
case $step in
hold)
  : "${BUNDLE_DIR:?}" "${BUNDLE_DIGEST:?}"
  head=$(git rev-parse HEAD 2>/dev/null) || refuse "no commit is checked out"
  [ "$head" = "$SOURCE" ] || refuse "the checkout is at $head, not source $SOURCE"
  dir_digest "$BUNDLE_DIR"
  [ "$digest" = "$BUNDLE_DIGEST" ] || refuse "the bundle's digest is $digest, not $BUNDLE_DIGEST, the one make named: the artifact is not the one make made"
  [ "$(find "$BUNDLE_DIR" -type f | wc -l | tr -d ' ')" = 1 ] && [ -f "$BUNDLE_DIR/tags.bundle" ] || refuse "the bundle folder holds more than tags.bundle"
  git bundle verify "$BUNDLE_DIR/tags.bundle" >/dev/null 2>&1 || refuse "the bundle does not verify against source's history"
  held=$(git bundle list-heads "$BUNDLE_DIR/tags.bundle" | awk '{print $2}' | LC_ALL=C sort)
  want=$(printf 'refs/tags/%s\n' "${tags[@]}" | LC_ALL=C sort)
  [ "$held" = "$want" ] || refuse "the bundle holds other refs than the tags make named"
  for t in "${tags[@]}"; do
    ! git rev-parse -q --verify "refs/tags/$t" >/dev/null || refuse "the tag $t already exists: the remote has it"
  done
  for t in "${tags[@]}"; do
    git fetch -q --no-tags "$BUNDLE_DIR/tags.bundle" "refs/tags/$t:refs/tags/$t" 2>/dev/null || refuse "the bundle could not be unbundled at $t"
    c=$(git rev-parse --verify -q "refs/tags/$t^{commit}") || refuse "the tag $t does not point to a commit"
    git merge-base --is-ancestor "$SOURCE" "$c" ||
      refuse "the tag $t points to $c, which is not source $SOURCE or a descendant of it"
  done
  echo "tag-push: ${#tags[@]} tags, each at source or past it: ${tags[*]}"
  ;;
push)
  specs=()
  for t in "${tags[@]}"; do
    git rev-parse -q --verify "refs/tags/$t" >/dev/null || refuse "the tag $t is not in the clone: hold did not run"
    listed=$(gitauth ls-remote "$remote" "refs/tags/$t" "refs/tags/$t^{}") || refuse "git ls-remote $remote failed"
    [ -z "$listed" ] || refuse "the tag $t already exists on the remote: $(awk 'NR == 1 {print $1}' <<<"$listed")"
    specs+=("refs/tags/$t:refs/tags/$t")
  done
  # With no low speed limit (docs/presets.md, "A fetch that stalls"): a push cut while GitHub works may have landed.
  GIT_HTTP_LOW_SPEED_LIMIT=0 gitauth push --atomic "$remote" "${specs[@]}" || refuse "git push of ${tags[*]} failed"
  for t in "${tags[@]}"; do
    want=$(git rev-parse "refs/tags/$t")
    got=$(gitauth ls-remote "$remote" "refs/tags/$t" | awk '{print $1}')
    [ "$got" = "$want" ] || refuse "the remote has $t at '$got', not at $want"
  done
  echo "tag-push: pushed ${tags[*]}, read back from the remote"
  summary "tag-push: pushed ${tags[*]} at source $SOURCE"
  out tags "$(jq -c . <<<"$TAGS")"
  ;;
*)
  refuse "no step '$step': hold or push"
  ;;
esac
