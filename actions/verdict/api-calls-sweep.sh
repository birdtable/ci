#!/usr/bin/env bash
# The weekly sweep of API calls (docs/api-calls.md): the heaviest runs of the public repositories of
# ORG. For each unarchived public repository it reads its RUNS most recent completed runs; in each, a
# job named verdict, or nightly-verdict, carries the annotation titled api-calls that actions/verdict adds, "run <total>".
# The runs are listed by that total, highest first, TOP of them. The sweep itself spends about
# 2 + 2 * RUNS calls per repository, and says so.
#
# In (environment): ORG, the organisation; GH_TOKEN; RUNS (default 5); TOP (default 10).
# Out: the table to stdout and to $GITHUB_STEP_SUMMARY. Exit 1 when the repository list cannot be read.
set -euo pipefail

: "${ORG:?ORG is not set}"
runs=${RUNS:-5}
top=${TOP:-10}
[[ $runs =~ ^[0-9]+$ && $top =~ ^[0-9]+$ ]] || { echo "::error title=api-calls::RUNS and TOP are whole numbers"; exit 1; }

repos=$(gh api --paginate "orgs/$ORG/repos?type=public&per_page=100" \
  --jq '.[] | select((.archived | not) and (.private | not)) | .name' | sort)
[ -n "$repos" ] || { echo "::error title=api-calls::no repository listed for $ORG"; exit 1; }

rows=$(mktemp)
trap 'rm -f "$rows"' EXIT
while IFS= read -r name; do
  [ "$name" != .github ] || continue
  ids=$(gh api "repos/$ORG/$name/actions/runs?status=completed&per_page=$runs" \
    --jq '.workflow_runs[] | "\(.id) \(.html_url)"' 2>/dev/null) || continue
  while read -r id url; do
    [ -n "$id" ] || continue
    job=$(gh api "repos/$ORG/$name/actions/runs/$id/jobs?per_page=100" \
      --jq '[.jobs[] | select(.name | test("(^| / )(nightly-)?verdict$")) | .id] | first // empty' 2>/dev/null) || continue
    [ -n "$job" ] || continue
    msg=$(gh api "repos/$ORG/$name/check-runs/$job/annotations" \
      --jq '[.[] | select(.title == "api-calls") | .message] | first // empty' 2>/dev/null) || continue
    [[ $msg =~ ^run\ ([0-9]+)$ ]] || continue
    printf '%s %s %s\n' "${BASH_REMATCH[1]}" "$name" "$url" >>"$rows"
  done <<<"$ids"
done <<<"$repos"

{
  echo "### api-calls: the heaviest runs (the last $runs completed runs of each public repository)"
  if [ -s "$rows" ]; then
    echo '| calls | repository | run |'
    echo '|---|---|---|'
    sort -rn "$rows" | head -n "$top" | while read -r n name url; do echo "| $n | $name | $url |"; done
  else
    echo "no run carried an api-calls annotation"
  fi
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
