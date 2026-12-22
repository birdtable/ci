#!/usr/bin/env bash
# os-proof: did the nightly test the tag's tree on every system? go-release-proof.yml's proof job asks
# this after tree-proof, and os-proof decides what the answer does. Its page: docs/go-release-proof.md,
# "os-proof".
#
# The nights that count are this repository's own completed runs, on main, by a schedule or a
# dispatch, of one of the files os-proof-paths names, whose head commit has the tag's tree: the
# newest seven of them. A system is a runner of os: it is green when, in one such run, its jobs all
# succeeded (unit for ubuntu-latest, os-leg <runner> for any other, os-report <runner> for an Intel
# macOS one), red when every run that ran it has one of its jobs not green, and absent when no run
# ran it. An Intel macOS runner is report-only: printed, never required. A run's jobs are read by
# run-jobs.sh, 30 a page: a page that fails, or a list that is not surely whole, is no answer from
# GitHub, never a system no run ran.
#
#   require   red unless every other system is green, naming each one that is not and the run.
#   report    prints each system and its run, a warning for each one not green, and passes.
#   off       asks GitHub nothing, prints nothing, and passes.
#
# In (environment): OS_PROOF (require, report or off), OS (JSON list of runners), PATHS (JSON list of
# workflow files, from the repository's root), TREE (the tag's 40-hex tree), REPO (github.repository),
# GH_TOKEN (actions: read).
# Out: os-proof=<JSON object of runner to green, red or absent> to $GITHUB_OUTPUT ({} when off), one
# "os-proof: ..." line per system, and exit 1 when require finds a system not green.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/run-jobs.sh
. "$(dirname "${BASH_SOURCE[0]}")/run-jobs.sh"

mode=${OS_PROOF:-report}
case $mode in
off)
  out os-proof '{}'
  exit 0
  ;;
require | report) ;;
*) red "go-release-proof: refused: os-proof is not one of require report off" ;;
esac
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and test("^[A-Za-z0-9_.-]+$"))' >/dev/null 2>&1 <<<"${OS:-}" ||
  red "go-release-proof: refused: os is not a JSON list of runner labels"
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and test("^\\.github/workflows/[A-Za-z0-9_.-]+\\.ya?ml$"))' >/dev/null 2>&1 <<<"${PATHS:-}" ||
  red "go-release-proof: refused: os-proof-paths is not a JSON list of files under .github/workflows"
[[ ${TREE:-} =~ ^[0-9a-f]{40}$ ]] || red "os-proof: the tree '${TREE:-}' is not 40 hex"
[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || red "os-proof: the repository '${REPO:-}' is not owner/name"

# not_green says one thing for a system that is not green: red under require, a warning under report.
nots=()
not_green() {
  nots+=("$1")
  if [ "$mode" = require ]; then
    echo "::error title=os-proof::$1"
  else
    echo "::warning title=os-proof::$1"
  fi
  summary "$1"
}
# Asking GitHub: under require a failed question is red, under report a warning and no answer.
err=$(mktemp)
trap 'rm -f "$err"' EXIT
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 200 "$err" | LC_ALL=C tr -c ' -~' ' '; }
unanswered() {
  if [ "$mode" = require ]; then red "os-proof: $1: $(asked)"; fi
  echo "::warning title=os-proof::$1: $(asked)"
  summary "os-proof: $1"
  out os-proof '{}'
  exit 0
}

# The runs that count, newest first, as "<id> <page>" lines.
runs=''
while IFS= read -r path; do
  path=${path%$'\r'}
  file=${path##*/}
  if ! page=$(ask "repos/$REPO/actions/workflows/$file/runs?branch=main&status=completed&per_page=100"); then
    unanswered "GitHub did not list $file's runs"
  fi
  found=$(jq -r --arg repo "$REPO" --arg tree "$TREE" --arg path "$path" '
    .workflow_runs // error("no runs") | .[]
    | select(.path == $path and .head_branch == "main" and .status == "completed")
    | select(.event == "schedule" or .event == "workflow_dispatch")
    | select((.repository.full_name // "") == $repo and (.head_repository.full_name // "") == $repo)
    | select((.head_commit.tree_id // "") == $tree)
    | select(.id | type == "number")
    | "\(.created_at // "") \(.id) \(.html_url // "")"' <<<"$page" 2>/dev/null) ||
    unanswered "GitHub's list of $file's runs could not be read"
  runs="$runs$found"$'\n'
done < <(jq -r '.[]' <<<"$PATHS")
runs=$(sort -r <<<"$runs" | awk 'NF { print $2, $3 }' | head -n 7)

# Each run's systems: runner<TAB>green|red. A job's name is the caller's "<job> / " and then go-nightly's.
seen=$(mktemp)
trap 'rm -f "$err" "$seen"' EXIT
while read -r id url; do
  [ -n "$id" ] || continue
  got=0
  read_jobs "$id" os-proof || got=$?
  case $got in
  0) ;;
  1) unanswered "GitHub did not list run $id's jobs, $unread" ;;
  *) unanswered "GitHub's list of run $id's jobs is not whole: $unread" ;;
  esac
  jq -r --arg url "${url:-run $id}" '
    [.jobs[]? | (.name | sub("^.* / "; "")) as $n
      | (if ($n | test("^unit ")) then "ubuntu-latest"
         elif ($n | test("^os-(leg|report) ")) then ($n | split(" ")[1])
         else empty end) as $r
      | {r: $r, ok: (.conclusion == "success")}]
    | group_by(.r)[] | "\(.[0].r)\t\(if all(.[]; .ok) then "green" else "red" end)\t\($url)"' \
    <<<"$listed" 2>/dev/null >>"$seen" || unanswered "GitHub's list of run $id's jobs could not be read"
done <<<"$runs"

result='{}'
while IFS= read -r r; do
  r=${r%$'\r'}
  green=$(awk -F '\t' -v r="$r" '$1 == r && $2 == "green" { print $3; exit }' "$seen")
  redrun=$(awk -F '\t' -v r="$r" '$1 == r && $2 == "red" { print $3; exit }' "$seen")
  if [ -n "$green" ]; then
    state=green
    echo "os-proof: $r: green in $green"
  elif [ -n "$redrun" ]; then
    state=red
  else
    state=absent
  fi
  result=$(jq -c --arg r "$r" --arg s "$state" '. + {($r): $s}' <<<"$result")
  [ "$state" = green ] && continue
  if [ "$state" = red ]; then why="red in $redrun"; else why="not run by any night of tree $TREE"; fi
  if is_intel_macos "$r"; then
    echo "os-proof: $r: $why (report-only, an Intel macOS runner)"
    summary "os-proof: $r: $why (report-only)"
    continue
  fi
  not_green "os-proof: $r: $why"
done < <(jq -r '.[]' <<<"$OS")
out os-proof "$result"
if [ "${#nots[@]}" -gt 0 ] && [ "$mode" = require ]; then
  echo "os-proof: require: ${#nots[@]} system(s) not green, so the release is not proven on every system"
  exit 1
fi
[ "${#nots[@]}" -eq 0 ] || echo "os-proof: report: ${#nots[@]} system(s) not green, printed above"
exit 0
