#!/usr/bin/env bash
# proof-join-run: finds the one run that proves a commit, and the artifacts it is to hand on. Its page:
# docs/proof-join.md. It runs none of the caller's code, and reads GitHub alone: no checkout.
#
# The commit has to be on the default branch. At most two commits' runs are asked for:
#   the head of the pull request that made the commit, whose pull_request runs of WORKFLOW count. Only when that
#     head has the commit's tree and already held the commit's first parent: GitHub takes a pull request's
#     workflow file from the merge of head and base, so otherwise the jobs need not have been the tree's own. And
#     only a run made before the merge.
#   the commit itself, whose workflow_dispatch runs of BY_HAND_WORKFLOW count. Only when that file, read at the
#     commit, has workflow_dispatch alone and without inputs: a run's record does not show its inputs.
# Of the runs in which a job PROOFS names ran, the newest counts, and it has to be green with each of those jobs
# green in it. An older green run never stands in for a newer one that is red, cancelled or still going. A run
# whose named jobs were all skipped is passed over.
#
# In (environment): SOURCE (the commit), REPO (owner/name), DEFAULT_BRANCH, WORKFLOW (a file in
# .github/workflows), BY_HAND_WORKFLOW (the same, or empty: no run by hand counts), PROOFS (a JSON list of {"job"}
# and {"job", "artifact", "file"}), STATE (a folder for the answer), GH_TOKEN (reads actions, contents and pull
# requests). Needs jq, and yq (mikefarah, v4) when BY_HAND_WORKFLOW is set.
# Out: $STATE/proof-run.json, read by the steps after this one; each run that does not count, and why, to the log;
# and exit 1 when no run proves the commit, or when an answer is not whole.
set -uo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/proof-join-lib.sh
. "$here/proof-join-lib.sh"
# shellcheck source=go-lib/run-jobs.sh
. "$here/run-jobs.sh"
# shellcheck source=go-lib/tree-runs.sh
. "$here/tree-runs.sh"

max_runs=100        # of one commit, one page: more is red, never cut
max_read=20         # runs whose jobs are read
max_proofs=40       # entries of PROOFS
max_archive=10485760 # bytes of one artifact's archive

# ------------------------------------------------------------------------------------------------
# The inputs.

source=${SOURCE:-}
hex40 "$source" || refuse "the source commit is not a full 40-hex commit sha in lower case"
[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || refuse "the repository is not owner/name"
branch=${DEFAULT_BRANCH:-}
if ! [[ $branch =~ ^[A-Za-z0-9_][A-Za-z0-9._/-]*$ ]] || [[ $branch == *..* ]]; then
  refuse "the default branch is '$(shown "$branch")', not a plain branch name"
fi
workflow_file() { [[ $1 =~ ^\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml$ ]]; }
workflow=${WORKFLOW:-}
workflow_file "$workflow" ||
  refuse "workflow is '$(shown "$workflow")', not a file in .github/workflows: name it from the repository's root"
by_hand=${BY_HAND_WORKFLOW:-}
if [ -n "$by_hand" ]; then
  workflow_file "$by_hand" ||
    refuse "by-hand-workflow is '$(shown "$by_hand")', not a file in .github/workflows: name it from the repository's root"
  command -v yq >/dev/null || refuse "yq is not on PATH: run this job on ubuntu-latest"
fi
[ -d "${STATE:-}" ] || refuse "no folder for the answer"

# proof-run.json is this workflow's own file beside the artifacts' folders, so no artifact has its name.
read_proofs=$(jq -c -s --argjson max "$max_proofs" '
  def printable: type == "string" and test("\\A[ -~]{1,200}\\z");
  def plain: type == "string" and test("\\A[A-Za-z0-9_.][A-Za-z0-9._-]{0,199}\\z") and (test("\\A[.]+\\z") | not);
  def judged:
    if length != 1 or (.[0] | type) != "array" then "is not one JSON list"
    else .[0]
      | if length == 0 or length > $max then "holds \(length) entries, not 1 to \($max)"
        elif all(.[]; type == "object" and (keys == ["job"] or keys == ["artifact", "file", "job"])) | not then
          "holds an entry that is neither {\"job\"} nor {\"job\", \"artifact\", \"file\"}"
        elif all(.[]; .job | printable) | not then "names a job that is not 1 to 200 printable ASCII characters"
        elif all(.[] | select(has("artifact")); (.artifact | plain) and (.file | plain)) | not then
          "names an artifact or a file with a character outside [A-Za-z0-9._-], a leading dash, or dots alone"
        elif any(.[] | select(has("artifact")); .artifact | ascii_downcase == "proof-run.json") then
          "names an artifact proof-run.json, which is this workflow'\''s own file"
        elif [.[] | select(has("artifact")) | .artifact | ascii_downcase] | length == 0 then "names no artifact"
        elif [.[] | select(has("artifact")) | .artifact | ascii_downcase] | length != (unique | length) then
          "names one artifact twice"
        else null end
    end;
  judged as $why | if $why == null then {ok: .[0]} else {why: $why} end
' <<<"${PROOFS:-}" 2>/dev/null) || refuse "proofs is not JSON"
why=$(jq -r '.why // empty' <<<"$read_proofs") || refuse "proofs could not be read"
[ -z "$why" ] || refuse "proofs $why"
proofs=$(jq -c '.ok' <<<"$read_proofs") || refuse "proofs could not be read"
names=$(jq -c '[.[].job] | unique' <<<"$proofs") || refuse "proofs could not be read"

# ------------------------------------------------------------------------------------------------
# The commit, and that it is on the default branch.

got=0
tree_of "$source" || got=$?
if [ "$got" = 1 ]; then
  ! grep -q 'HTTP 404' "$err" || refuse "$REPO has no commit $source"
  refuse "could not ask GitHub for the commit $source, which takes contents: read: $(asked)"
fi
[ "$got" = 0 ] || refuse "GitHub's answer for the commit $source names no tree"
tree=$commit_tree
parent=$(jq -r '.parents[0].sha // empty' <<<"$body") || refuse "GitHub's answer for the commit $source could not be read"

# The branch by its full ref: a tag of the same name is another ref.
get "repos/$REPO/git/ref/heads/$branch" "the branch $branch" "contents: read"
tip=$(jq -r --arg ref "refs/heads/$branch" 'select(.ref == $ref and .object.type == "commit") | .object.sha // empty' <<<"$body" 2>/dev/null)
hex40 "$tip" || refuse "GitHub's answer for the branch $branch names no commit of refs/heads/$branch"

# holds says whether the commit $2 holds the commit $1: $1 is then their merge base.
holds() {
  local base
  get "repos/$REPO/compare/$1...$2?per_page=1" "what $2 holds" "contents: read"
  base=$(jq -r '.merge_base_commit.sha // empty' <<<"$body" 2>/dev/null)
  hex40 "$base" || refuse "GitHub's answer for $1...$2 names no merge base"
  [ "$base" = "$1" ]
}
holds "$source" "$tip" || refuse "the commit $source is not on $branch, whose tip is $tip: a proof is joined for a commit of $branch alone"
say "$source is on $branch and has the tree $tree"

# ------------------------------------------------------------------------------------------------
# The runs that may count: of the pull request's head, and those by hand.

# pull_head sets head and merged to the head and the merge time of the pull request that made the commit, or
# returns 1 with why set, and then no pull request's run counts.
head='' merged=''
pull_head() {
  local found
  get "repos/$REPO/commits/$source/pulls?per_page=100" "the pull requests of $source" "pull-requests: read"
  found=$(jq -r --arg repo "$REPO" --arg branch "$branch" --arg source "$source" "$run_rules"'
    if type != "array" or length >= 100 then "bad"
    else [.[] | select(.merge_commit_sha == $source and .merged_at != null)]
      | if length != 1 then "none \(length) merged pull requests name it as their merge commit, not one"
        else .[0]
          | if .base.repo.full_name != $repo or .base.ref != $branch then
              "none its pull request went into \(.base.ref | shown) of \(.base.repo.full_name | shown), not \($branch) of \($repo)"
            elif .head.repo.full_name != $repo then
              "none its pull request came from a fork, \(.head.repo.full_name | shown)"
            elif (.head.sha | tostring | test("\\A[0-9a-f]{40}\\z"))
              and (.merged_at | tostring | test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\\z")) then
              "take \(.head.sha) \(.merged_at)"
            else "bad" end
        end
    end' <<<"$body" 2>/dev/null)
  case $found in
  'take '*) read -r _ head merged <<<"$found" ;;
  'none '*)
    why=${found#none }
    return 1
    ;;
  *) refuse "GitHub's answer for the pull requests of $source is not a whole list of them" ;;
  esac
  got=0
  tree_of "$head" || got=$?
  [ "$got" != 1 ] || refuse "could not ask GitHub for the pull request's head $head, which takes contents: read: $(asked)"
  [ "$got" = 0 ] || refuse "GitHub's answer for the pull request's head $head names no tree"
  if [ "$commit_tree" != "$tree" ]; then
    why="its pull request's head $head has the tree $commit_tree, not $tree"
    return 1
  fi
  if ! hex40 "$parent"; then
    why="it has no first parent"
    return 1
  fi
  if ! holds "$parent" "$head"; then
    why="its pull request's head $head did not hold its first parent $parent, so its runs took their workflow from another tree"
    return 1
  fi
}

# by_hand_counts returns 1 with why set when no run by hand counts.
by_hand_counts() {
  local text doc only
  if [ -z "$by_hand" ]; then
    why="by-hand-workflow is empty"
    return 1
  fi
  if ! body=$(ask "repos/$REPO/contents/$by_hand?ref=$source"); then
    if grep -q 'HTTP 404' "$err"; then
      why="$source holds no file $by_hand"
      return 1
    fi
    refuse "could not ask GitHub for $by_hand at $source, which takes contents: read: $(asked)"
  fi
  text=$(jq -r --arg path "$by_hand" 'select(.type == "file" and .path == $path and .encoding == "base64")
    | .content | gsub("\\s"; "") | @base64d' <<<"$body" 2>/dev/null)
  [ -n "$text" ] || refuse "GitHub's answer for $by_hand at $source is not that file"
  doc=$(yq -o=json 'explode(.)' <<<"$text" 2>/dev/null) || refuse "$by_hand at $source is not YAML this check can read"
  only=$(jq -s 'length == 1 and (.[0] | type == "object"
    and (.on | . == "workflow_dispatch" or . == ["workflow_dispatch"] or . == {"workflow_dispatch": null}))' <<<"$doc" 2>/dev/null)
  if [ "$only" != true ]; then
    why="$by_hand at $source is started by more than a workflow_dispatch without inputs"
    return 1
  fi
}

# runs_of adds to runs those of the workflow file $2 at the commit $3 that count, each a run of the event $1.
runs='[]'
runs_of() {
  local event=$1 file=$2 at=$3 whole judged line
  get "repos/$REPO/actions/workflows/${file##*/}/runs?head_sha=$at&exclude_pull_requests=true&per_page=100" "the runs of $file at $at" "actions: read"
  whole=$(jq -r --argjson max "$max_runs" 'if (.workflow_runs | type) != "array" or (.total_count | type) != "number" then "GitHub'\''s answer is not a list of runs and their number"
    elif .total_count != (.workflow_runs | length) or .total_count > $max then "GitHub counts \(.total_count) and lists \(.workflow_runs | length)"
    else "whole" end' <<<"$body" 2>/dev/null)
  [ "$whole" = whole ] || refuse "the list of the runs of $file at $at ends before every run is read: ${whole:-it could not be read}"
  # A run GitHub dates in no way this can read might be the newest, so it is red and not passed over.
  judged=$(jq -c --arg repo "$REPO" --arg file "$file" --arg event "$event" --arg at "$at" --arg merged "$merged" "$run_rules"'
    def time: type == "string" and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\\z");
    [.workflow_runs[] | {run: ., why: (not_ours($repo; $file; "")
      // if .head_sha != $at then "it ran \(.head_sha | shown), not \($at)"
         elif .event != $event then "a \(.event | shown) run of \($file) is no proof, a \($event) run is"
         elif ((.created_at | time) and (.run_started_at | time) and (.run_attempt | type) == "number") | not then error("dates")
         elif $event == "pull_request" and .created_at >= $merged then "it was made at \(.created_at), not before the merge at \($merged)"
         else null end)}]' <<<"$body" 2>/dev/null) || refuse "the runs of $file at $at do not say when each was made"
  while IFS= read -r line; do
    [ -z "$line" ] || say "$line"
  done < <(jq -r "$run_rules"'.[] | select(.why != null) | "run \(.run.id | shown) does not count: \(.why)"' <<<"$judged")
  runs=$(jq -c -s '.[0] + [.[1][] | select(.why == null) | .run]' <<<"$runs"$'\n'"$judged") || refuse "the runs of $file at $at could not be read"
}

if pull_head; then runs_of pull_request "$workflow" "$head"; else say "no pull request's run counts for $source: $why"; fi
if by_hand_counts; then runs_of workflow_dispatch "$by_hand" "$source"; else say "no run by hand counts for $source: $why"; fi

# ------------------------------------------------------------------------------------------------
# The newest of them in which a named job ran.

runs=$(jq -c 'sort_by(.run_started_at, .id) | reverse' <<<"$runs") || refuse "the runs could not be put in order"
count=$(jq 'length' <<<"$runs")
[[ $count =~ ^[0-9]+$ ]] || refuse "the runs could not be counted"
run='' url=''
for ((i = 0; i < count; i++)); do
  [ "$i" -lt "$max_read" ] || refuse "none of the $max_read newest runs had a named job run in it, and no more are read"
  run=$(jq -c --argjson i "$i" '.[$i]' <<<"$runs")
  id=$(jq -r '.id' <<<"$run") url=$(jq -r '.html_url' <<<"$run")
  # A run still going may not list the named jobs yet, so it counts as one in which they ran.
  state=$(jq -r "$run_rules"'.status | shown' <<<"$run")
  [ "$state" = completed ] || refuse "the newest run is not over, it is $state, and an older one does not stand in for it: $url"
  got=0
  read_jobs "$id" proof-join || got=$?
  [ "$got" != 1 ] || refuse "could not ask GitHub for run $id's jobs, $unread, which takes actions: read: $(asked)"
  [ "$got" = 0 ] || refuse "run $id's jobs are not read whole: ${unread:-no reason}"
  ran=$(jq --argjson names "$names" 'any(.jobs[]; .conclusion != "skipped" and (.name | IN($names[])))' <<<"$listed" 2>/dev/null)
  case $ran in
  true) break ;;
  false) say "run $id is passed over: no named job ran in it" ;;
  *) refuse "run $id's jobs could not be read" ;;
  esac
  run=
done
[ -n "$run" ] || refuse "no run proves $source: start ${by_hand:-a run that counts} by hand on it, and wait until it is green"

conclusion=$(jq -r "$run_rules"'.conclusion | shown' <<<"$run")
[ "$conclusion" = success ] ||
  refuse "the newest run in which a named job ran is $conclusion, not success, and an older one does not stand in for it: $url"

# Each named job once and green. And no job beside them that differs in a matrix value alone: a list of shards
# with one left out would prove less than it says.
why=$(jq -r --argjson names "$names" "$run_rules"'
  def shape: until(test("\\([^()]*\\)") | not; gsub("\\([^()]*\\)"; "\u0001"));
  .jobs as $jobs
  | ([$names[] | select(shape != .) | shape] | unique) as $shapes
  | [ ($names[] as $n | [$jobs[] | select(.name == $n)]
        | if length == 0 then "job \($n) is not in it"
          elif length > 1 then "job \($n) is in it \(length) times"
          elif .[0].conclusion != "success" then "job \($n) is \(.[0].conclusion // .[0].status | shown), not success"
          else empty end),
      ($jobs[] | .name | strings | select((IN($names[]) | not) and (shape | IN($shapes[])))
        | "job \(shown) is a shard that proofs does not name")
    ] | join("; ")' <<<"$listed" 2>/dev/null) || refuse "run $id's jobs could not be read"
[ -z "$why" ] || refuse "run $id does not prove $source: $why: $url"

# ------------------------------------------------------------------------------------------------
# One artifact of each name. GitHub's record names an artifact's run, not the job that uploaded it.

taken='[]'
while IFS=$'\t' read -r artifact file; do
  get "repos/$REPO/actions/runs/$id/artifacts?name=$artifact&per_page=100" "run $id's artifact $artifact" "actions: read"
  one=$(jq -c --arg name "$artifact" --arg file "$file" --argjson run "$run" --argjson max "$max_archive" "$run_rules"'
    if (.artifacts | type) != "array" or .total_count != (.artifacts | length) then {why: "the list of them is not whole"}
    else [.artifacts[] | select(.name == $name)] as $all
      | [$all[] | select(.expired == false)]
      | if length == 0 and ($all | length) > 0 then {why: "it has expired"}
        elif length != 1 then {why: "there are \(length) of that name, not one"}
        else .[0]
          | if .workflow_run.id != $run.id or .workflow_run.head_sha != $run.head_sha then {why: "it is not of that run and its commit"}
            elif (.id | tostring | test("\\A[0-9]+\\z") | not) then {why: "its id is not a number"}
            elif (.digest | tostring | test("\\Asha256:[0-9a-f]{64}\\z") | not) then {why: "GitHub records no sha256 of it"}
            elif (.size_in_bytes | type) != "number" or .size_in_bytes > $max then {why: "it has \(.size_in_bytes | shown) bytes, and \($max) are read"}
            else {take: {artifact: $name, file: $file, id, digest}} end
        end
    end' <<<"$body" 2>/dev/null) || refuse "GitHub's answer for run $id's artifact $artifact could not be read"
  why=$(jq -r '.why // empty' <<<"$one") || refuse "run $id's artifact $artifact could not be judged"
  [ -z "$why" ] || refuse "run $id's artifact $artifact is not taken: $why: $url"
  taken=$(jq -c -s '.[0] + [.[1].take]' <<<"$taken"$'\n'"$one") || refuse "run $id's artifact $artifact could not be kept"
done < <(jq -r '.[] | select(has("artifact")) | [.artifact, .file] | @tsv' <<<"$proofs")

# Every artifact that was asked for, or nothing: a loop that ended early is no proof.
jq -n -e --argjson proofs "$proofs" --argjson taken "$taken" \
  '[$proofs[] | select(has("artifact")) | .artifact] == [$taken[].artifact]' >/dev/null || refuse "not every artifact was read"

jq -n --arg source "$source" --arg tree "$tree" --argjson run "$run" --argjson names "$names" --argjson taken "$taken" "$run_rules"'
  {source: $source, tree: $tree, run: $run.id, attempt: $run.run_attempt, url: $run.html_url, workflow: $run.path,
   event: $run.event, head: $run.head_sha,
   ci: [$run.referenced_workflows[]? | select(.path | tostring | startswith("birdtable/ci/")) | {path: (.path | shown), sha: (.sha | shown)}],
   jobs: $names, artifacts: $taken}' >"$STATE/proof-run.json" || refuse "could not write the answer"
say "run $id proves $source: green, $(jq 'length' <<<"$names") named jobs green in it, $(jq 'length' <<<"$taken") artifacts to take: $url"
