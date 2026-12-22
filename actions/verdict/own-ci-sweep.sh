#!/usr/bin/env bash
# The weekly sweep of own-ci (docs/own-ci.md): own-ci.sh on the default branch of every public,
# unarchived repository of ORG. Left out: ci, which is the standard, and .github, whose workflows are
# the standard's too. A private repository is not read: this repository's token cannot, and it holds
# no other.
#
# In (environment): ORG, the organisation; GH_TOKEN. Out: one block per repository, the same to
# $GITHUB_STEP_SUMMARY, and exit 1 when any repository is red or the list cannot be read.
set -euo pipefail

: "${ORG:?ORG is not set}"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

repos=$(gh api --paginate "orgs/$ORG/repos?type=public&per_page=100" \
  --jq '.[] | select((.archived | not) and (.private | not)) | .name' | sort)
[ -n "$repos" ] || { echo "::error title=own-ci::no repository listed for $ORG"; exit 1; }

red=0
while IFS= read -r name; do
  case $name in ci | .github) continue ;; esac
  status=green
  out=$(env -u WORKFLOWS_DIR -u GITHUB_STEP_SUMMARY REPO="$ORG/$name" REF= NONE_OK=true bash "$here/own-ci.sh" 2>&1) || {
    status=red
    red=1
  }
  echo "== $name: $status"
  printf '%s\n' "$out"
  {
    echo "### $name: $status"
    echo '```'
    printf '%s\n' "$out" | sed 's/^::error title=own-ci:://; s/^::warning title=secrets settings:://; s/^::warning title=required checks:://'
    echo '```'
  } >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
done <<<"$repos"
[ "$red" = 0 ]
