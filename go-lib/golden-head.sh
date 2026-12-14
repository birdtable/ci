#!/usr/bin/env bash
# golden-head: the commit go-golden-update.yml writes the goldens at. Its page: docs/go-golden-update.md.
#
# The branch's head on the caller's repository, read with git ls-remote: exactly one ref,
# refs/heads/<branch>, and a 40-hex commit. The checkout takes that commit, never the input's text, so
# no dispatch runs a fork's commit or a tag's.
#
# A public repository is read anonymously. A private or internal one, which refuses that, is read with
# the job's token, GH_TOKEN, which the workflow passes only there: in git's environment, as GitHub's
# checkout sends it, never in an argument; this step runs nothing of the caller's.
#
# In (environment): BRANCH (already refused by golden-inputs.sh), REPO_URL, GH_TOKEN (empty in a public
# repository), SERVER_URL (github.server_url).
# Out: sha to $GITHUB_OUTPUT; exit 1 unless exactly one branch of that name has a commit.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "golden-update: $1, so nothing runs"; }

lsremote() {
  if [ -n "${GH_TOKEN:-}" ]; then
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.${SERVER_URL:-https://github.com}/.extraheader" \
      GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')" \
      git ls-remote "$@"
  else
    git ls-remote "$@"
  fi
}
heads=$(lsremote "$REPO_URL" "refs/heads/$BRANCH") || refuse "git ls-remote failed"
lines=$(printf '%s\n' "$heads" | grep -c . || true)
[ "$lines" -eq 1 ] || refuse "refs/heads/$BRANCH is $lines refs on this repository, not one"
sha=${heads%%$'\t'*}
ref=${heads#*$'\t'}
[ "$ref" = "refs/heads/$BRANCH" ] || refuse "ls-remote gave $ref, not refs/heads/$BRANCH"
[[ $sha =~ ^[0-9a-f]{40}$ ]] || refuse "the head is not a commit's name"
echo "$BRANCH is at $sha: the goldens are written at this commit"
out sha "$sha"
