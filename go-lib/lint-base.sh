#!/usr/bin/env bash
# lint-base: in a repository that is not public, the commit a lint that reports only what a change adds
# (golangci-lint's new-from-rev) diffs against, fetched with the job's token before the task's step. Its
# page: docs/go-lib.md, "extra-checks".
#
# extra-check.sh fetches that commit itself when a shallow checkout lacks it, without a credential, which
# a public origin answers and a private one refuses. So in a private or internal repository the workflow
# passes this step the job's token, GH_TOKEN, and this step fetches first: the token goes in git's
# environment, as GitHub's own checkout sends it, never in an argument or the clone's config, and in this
# step alone, so the repository's task never holds it. With GH_TOKEN empty (a public repository) this
# does nothing and extra-check.sh fetches as before.
#
# In (environment): JOB (the job's name, for the messages), GH_TOKEN, SERVER_URL (github.server_url).
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

: "${JOB:=extra-check}"
[ -n "${GH_TOKEN:-}" ] || exit 0
base=$(sed -n 's/^[[:space:]]*new-from-rev:[[:space:]]*\([0-9a-f]\{40\}\)\([^0-9a-f].*\)\{0,1\}$/\1/p' .golangci.yml .golangci.yaml 2>/dev/null | head -n 1)
[ -n "$base" ] || exit 0
git cat-file -e "$base^{commit}" 2>/dev/null && exit 0
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.${SERVER_URL:-https://github.com}/.extraheader" \
  GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')" \
  git fetch --quiet --depth=1 origin "$base" 2>/dev/null ||
  red "$JOB: the lint config's new-from-rev is $base, which this checkout lacks and cannot fetch from origin with the job's token: the lint would report every finding from before it"
echo "$JOB: the lint's base $base fetched with the job's token"
