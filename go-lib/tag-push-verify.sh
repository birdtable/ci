#!/usr/bin/env bash
# tag-push-verify: before verify's tasks run, each tag push read back from the remote is in the clone,
# fetched with the checkout (all tags, after the push), at the commit the remote has. Its page:
# docs/tag-push.md.
#
# In (environment): SOURCE, TAGS (push's JSON list). Out: nothing.
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB=verify

: "${SOURCE:?}"
head=$(git rev-parse HEAD 2>/dev/null) || refuse "no commit is checked out"
[ "$head" = "$SOURCE" ] || refuse "the checkout is at $head, not source $SOURCE"
n=0
while IFS= read -r t; do
  tag_ok "$t" || refuse "the tag '$t' is not a plain tag name"
  git rev-parse -q --verify "refs/tags/$t^{commit}" >/dev/null || refuse "the tag $t pushed is not in the clone: the checkout did not fetch it"
  n=$((n + 1))
done < <(jq -r '.[]?' <<<"${TAGS:-}" 2>/dev/null)
[ "$n" -gt 0 ] || refuse "push named no tags: '${TAGS:-}'"
echo "tag-push: verify: $n tags in the clone, at source $SOURCE"
