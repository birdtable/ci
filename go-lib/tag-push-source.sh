#!/usr/bin/env bash
# tag-push-source: after the caller is checked out in full at source, source is the commit checked out
# and is on the remote (a branch or a tag of origin holds it), and the tags the clone holds, which are
# the remote's, are written down before the tasks run. Its page: docs/tag-push.md.
#
# In (environment): SOURCE, STATE (a folder, made, for the tags file). Out: nothing; STATE/tags.before.
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB='make'

: "${SOURCE:?}" "${STATE:?}"
head=$(git rev-parse HEAD 2>/dev/null) || refuse "no commit is checked out"
[ "$head" = "$SOURCE" ] || refuse "the checkout is at $head, not source $SOURCE"
holders=$(git for-each-ref --contains "$SOURCE" --format='%(refname)' refs/remotes/origin refs/tags | head -1)
[ -n "$holders" ] || refuse "source $SOURCE is not on the remote: no branch or tag of origin holds it"
mkdir -p "$STATE"
git for-each-ref --format='%(refname) %(objectname)' refs/tags | LC_ALL=C sort >"$STATE/tags.before"
echo "tag-push: source $SOURCE is on the remote ($holders); $(wc -l <"$STATE/tags.before" | tr -d ' ') tags before the tasks"
