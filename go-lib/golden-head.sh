#!/usr/bin/env bash
# golden-head: the commit go-golden-update.yml writes the goldens at. Its page: docs/go-golden-update.md.
#
# The branch's head on the caller's repository, read anonymously with git ls-remote: exactly one ref,
# refs/heads/<branch>, and a 40-hex commit. The checkout takes that commit, never the input's text, so
# no dispatch runs a fork's commit or a tag's.
#
# In (environment): BRANCH (already refused by golden-inputs.sh), REPO_URL.
# Out: sha to $GITHUB_OUTPUT; exit 1 unless exactly one branch of that name has a commit.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "golden-update: $1, so nothing runs"; }

heads=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH") || refuse "git ls-remote failed"
lines=$(printf '%s\n' "$heads" | grep -c . || true)
[ "$lines" -eq 1 ] || refuse "refs/heads/$BRANCH is $lines refs on this repository, not one"
sha=${heads%%$'\t'*}
ref=${heads#*$'\t'}
[ "$ref" = "refs/heads/$BRANCH" ] || refuse "ls-remote gave $ref, not refs/heads/$BRANCH"
[[ $sha =~ ^[0-9a-f]{40}$ ]] || refuse "the head is not a commit's name"
echo "$BRANCH is at $sha: the goldens are written at this commit"
out sha "$sha"
