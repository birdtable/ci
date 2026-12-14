#!/usr/bin/env bash
# The changes action's first step: the base commit a shallow checkout may lack, fetched once. Whether it
# worked decides nothing here: run.sh reads the diff itself, and a diff it cannot read runs everything.
#
# A public repository is fetched without a credential. A private or internal one, which refuses that, is
# fetched with the job's token, GH_TOKEN, which the action passes only there: in git's environment, as
# GitHub's own checkout sends it, never in an argument or the clone's config. This step runs nothing of
# the caller's.
#
# In (environment): INPUT_BASE, GH_TOKEN (empty in a public repository), SERVER_URL (github.server_url).
set -uo pipefail

base=${INPUT_BASE:-}
[[ $base =~ ^[0-9a-f]{40}$ ]] || exit 0
git cat-file -e "$base^{commit}" 2>/dev/null && exit 0
if [ -n "${GH_TOKEN:-}" ]; then
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="http.${SERVER_URL:-https://github.com}/.extraheader" \
    GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')" \
    git fetch --no-tags --depth=1 origin "$base"
else
  git fetch --no-tags --depth=1 origin "$base"
fi || echo "changes: the base commit could not be fetched"
exit 0
