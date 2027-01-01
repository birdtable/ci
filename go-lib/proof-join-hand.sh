#!/usr/bin/env bash
# proof-join-hand: what the job fetch hands to the job join. The files go as an artifact, and the sha256 of each goes as an
# output of the job: a sum inside the artifact would prove nothing, since who changes the one can change the other. Its
# page: docs/proof-join.md.
#
# In (environment): STATE (the folder with proof-run.json and parts/), GITHUB_OUTPUT, GITHUB_STEP_SUMMARY.
# Out: $STATE/parts/proof-run.json beside the files; sums, a JSON list of {"path", "sha256"}, source and run-url to
# $GITHUB_OUTPUT; and the run that proves the commit, in the summary.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"

list=$(chosen '.artifact, .file') || refuse "there is no list of artifacts to hand on"
cp "$STATE/proof-run.json" "$STATE/parts/proof-run.json" || refuse "could not put proof-run.json beside the files"

sums='[]'
add() { # $1 a file's path below parts/
  local sum
  [ -f "$STATE/parts/$1" ] || refuse "there is no file $1 to hand on"
  sum=$(sha256_of "$STATE/parts/$1")
  sums=$(jq -c --arg path "$1" --arg sum "$sum" '. + [{path: $path, sha256: $sum}]' <<<"$sums") || refuse "the sums could not be written"
}
while IFS=$'\t' read -r artifact file; do add "$artifact/$file"; done <<<"$list"
add proof-run.json

out sums "$sums"
source=$(jq -r ".source" "$STATE/proof-run.json")
hex40 "$source" || refuse "proof-run.json names no commit"
out source "$source"
out run-url "$(jq -r '.url' "$STATE/proof-run.json")"

# Indented by four, so no name in it is read as Markdown.
summary "### The run that proves the commit"
summary ""
summary "$(jq -r '
  "    commit     \(.source)",
  "    tree       \(.tree)",
  "    run        \(.url), attempt \(.attempt)",
  "    workflow   \(.workflow), by \(.event), at \(.head)",
  (.ci[] | "    called     \(.path), at \(.sha)"),
  (.jobs[] | "    green job  \(.)"),
  (.artifacts[] | "    artifact   \(.artifact)/\(.file), id \(.id), \(.digest)")' "$STATE/proof-run.json")"
say "$(jq 'length' <<<"$sums") files to hand on"
