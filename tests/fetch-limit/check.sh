#!/usr/bin/env bash
# The fetch limit rule, docs/presets.md, "A fetch that stalls": under <root>, each workflow with an
# actions/checkout step sets GIT_HTTP_LOW_SPEED_LIMIT: 1000 and GIT_HTTP_LOW_SPEED_TIME: 60 in its own
# top-level env, each composite action (actions/**) with one sets them on that step, and nothing else in
# a workflow or an action names git's low speed settings, so no job or step undoes them. In each run: and
# in each *.sh of every top-level folder but tests/ and tools/, a push, in any spelling, has
# GIT_HTTP_LOW_SPEED_LIMIT=0 right before it, and nothing else but a comment names the settings
# (scripts.pl beside this file reads both). Each workflow and action is read with its anchors and aliases
# expanded.
#
# Usage: check.sh <repository root>. Needs jq, perl, and yq (mikefarah, v4): YQ, or yq on PATH.
# Out: one ::error line for each thing wrong, and exit 1; otherwise a line of what it read and exit 0.
# A tree with no checkout is red: the rule must read something.
set -euo pipefail
root=${1:?usage: check.sh <repository root>}
here=$(cd "$(dirname "$0")" && pwd)
yq=${YQ:-yq}

# shellcheck disable=SC2016 # jq's own variables
rule='
def want: {GIT_HTTP_LOW_SPEED_LIMIT: "1000", GIT_HTTP_LOW_SPEED_TIME: "60"};
def named: test("GIT_HTTP_LOW_SPEED|http\\.lowSpeed"; "i");
def checkout: (.uses? // "") | tostring | ascii_downcase | startswith("actions/checkout@");
def fields: if type == "object" then . else {} end;
def unset($where): fields as $env | want | to_entries[]
  | ($env[.key] // "not set" | tostring) as $is | select($is != .value)
  | "wrong \($where): \(.key) is \($is), not \(.value)";
def bare: if (.env? | type) == "object" then .env |= with_entries(select(.key as $k | want | has($k) | not)) else . end;
def elsewhere:
  (paths | select(.[-1] | type == "string" and named) | "wrong \(map_values(tostring) | join(".")): git'\''s low speed is set here too"),
  (paths(type == "string" and named) | select(.[-1] != "run") | "wrong \(map_values(tostring) | join(".")): its text names git'\''s low speed");
def runs: paths(type == "string") as $p | select($p[-1] == "run")
  | "run \($p | map(tostring) | join("."))\t\(getpath($p) | @base64)";
runs,
if has("runs") then
  ((.runs.steps // []) | to_entries[] | select(.value | checkout)
    | "checkout", (.key as $i | .value.env | unset("step \($i + 1)'\''s env"))),
  (if .runs.steps then .runs.steps |= [.[] | if checkout then bare else . end] else . end | elsewhere)
else
  ([.jobs[]?.steps[]? | select(checkout)] | length) as $n
  | (range($n) | "checkout"),
    (if $n > 0 then .env | unset("the top-level env") else empty end),
    ((if $n > 0 then bare else . end) | elsewhere)
end'

files=0
checkouts=0
bad=0
texts= # what scripts.pl reads
red() { # $1 the file, $2 what is wrong
  echo "::error file=$1,title=fetch-limit::$1: $2"
  bad=$((bad + 1))
}

while IFS= read -r f; do
  [ -n "$f" ] || continue
  rel=${f#"$root"/}
  json=$("$yq" -o=json 'explode(.)' "$f")
  said=$(jq -r "$rule" <<<"$json")
  held=0
  while IFS= read -r line; do
    case $line in
    checkout) checkouts=$((checkouts + 1)) held=1 ;;
    'run '*) texts+="$rel"$'\t'"${line#run }"$'\n' ;;
    'wrong '*) red "$rel" "${line#wrong }" ;;
    esac
  done <<<"$said"
  files=$((files + held))
done < <(
  for f in "$root"/.github/workflows/*.yml "$root"/.github/workflows/*.yaml; do [ ! -e "$f" ] || echo "$f"; done
  [ ! -d "$root/actions" ] || find "$root/actions" -type f \( -name action.yml -o -name action.yaml \) | sort
)

while IFS= read -r f; do
  [ -n "$f" ] || continue
  texts+=${f#"$root"/}$'\n'
done < <(
  find "$root" -mindepth 2 -type f -name '*.sh' ! -path "$root/tests/*" ! -path "$root/tools/*" ! -path "$root/.git/*" | sort
)
said=$(printf %s "$texts" | perl "$here/scripts.pl" "$root")
while IFS=$'\t' read -r f what; do
  [ -z "$f" ] || red "$f" "$what"
done <<<"$said"

if [ "$checkouts" -eq 0 ]; then
  echo "::error title=fetch-limit::$root has no actions/checkout step: the rule read nothing"
  exit 1
fi
if [ "$bad" -gt 0 ]; then
  echo "fetch-limit: $bad wrong"
  exit 1
fi
echo "fetch-limit: $checkouts checkouts in $files files, each under the limit"
