#!/usr/bin/env bash
# release-nightly-jobs: go-release.yml's read of jobs of the caller's nightly that must have passed, when
# nightly-jobs names them: at the tag's commit, or, with "night": "newest", in the newest full night.
# Its page: docs/go-release.md, "nightly-jobs".
#
# The runs read are those of the workflow on main at the tag's commit that a schedule or a dispatch
# started, one query for each event, with no age limit. They are walked from the newest by created_at:
# a run in its first attempt that has not completed is passed over, since it has said nothing yet; a
# run being run again (a later attempt, not completed) is red, since it had an answer and an older run
# must not stand in for it; the first completed run is the one read, whatever its own conclusion, with
# no older one read in its place. That run must have tested the commit: a night that ran deps alone has
# a green gate and says nothing of the tree, so where it lists unit jobs, each job that calls
# go-nightly must have one that ended, green or red. Each job named must be
# in it exactly once, by its full name, completed with success. The names are data to jq, never a part
# of its program or of a pattern.
#
# With "night": "newest" that walk differs in this alone. A quiet night is passed over too: a completed
# run that lists unit jobs, all of them skipped, with the gate of each job that calls go-nightly green. A
# main that has not moved and the scan alone both look so. A job named that it lists must have ended success
# or skipped there: any other end is the newest word on that job, and is red. When no run at the tag's commit is left, the
# newest runs on main are walked in the same way, whatever their commit, and the first one not passed
# over is judged: it must have been created within two days of NOW, and its commit must be in the history
# of the tag's. A full night that was cancelled is red, whatever its named jobs did. No older night is
# read in place of a red one. Each walk is of the newest WALK runs: when all of those are passed over, an
# older one is not looked for, and the tag is red.
#
# In (environment): GH_TOKEN (actions: read), REPO (owner/name), SHA (the tag's commit), NIGHTLY_JOBS
# ({"workflow": "<file>", "jobs": ["<a job's full name>", ...]}, and "night": "newest" or no such key), NOW
# (release-nights.sh's). With "newest", contents: read too, for the history.
# Out: a line in the job summary. Red, with one ::error line, on any doubt: the tag fails closed.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/run-jobs.sh
. "$(dirname "${BASH_SOURCE[0]}")/run-jobs.sh"
# shellcheck source=go-lib/release-nights.sh
. "$(dirname "${BASH_SOURCE[0]}")/release-nights.sh"

# With "newest", about says which night was read and todo what to do; both are empty otherwise.
about='' todo=''
refuse() {
  local why="$*${about:+. $about}${todo:+. $todo}"
  summary "- nightly-jobs: red: $why"
  red "go-release: nightly-jobs: refused: $why"
}

: "${REPO:?}" "${SHA:?}" "${NIGHTLY_JOBS:?}"

# The value is judged whole before GitHub is asked anything. It is never printed: it could hold a line
# of its own.
why=$(jq -r -s '
  if length != 1 or (.[0] | type != "object") then "it is not one JSON object"
  else .[0]
    | has("night") as $asks | .night as $night | del(.night)
    | if keys != ["jobs", "workflow"] then "its keys are not workflow and jobs alone" + (if $asks then ", beside night" else "" end)
      elif $asks and $night != "newest" then "night is not \"newest\", the one value it takes"
      elif (.workflow | type != "string" or (test("\\A[A-Za-z0-9._-]+\\.ya?ml\\z") | not))
      then "workflow is not a workflow file\u0027s name, such as long-runs.yml"
      elif (.jobs | type != "array" or length == 0) then "jobs is not a list of job names, or is empty"
      elif (.jobs | all(.[]; type == "string" and length > 0) | not) then "jobs holds a name that is empty or no string"
      elif (.jobs | any(.[]; test("[[:cntrl:]]"))) then "jobs holds a name with a control character"
      elif (.jobs | length != (unique | length)) then "jobs names a job twice"
      else "good" end
  end' <<<"$NIGHTLY_JOBS" 2>/dev/null) || why='it is not JSON'
[ "$why" = good ] || refuse "nightly-jobs cannot be used: $why"
file=$(jq -r .workflow <<<"$NIGHTLY_JOBS")
want=$(jq -c .jobs <<<"$NIGHTLY_JOBS")
named=$(jq -r 'map(@json) | join(", ")' <<<"$want")
night=$(jq -r '.night // "commit"' <<<"$NIGHTLY_JOBS")

WALK=30
again='Run the release again, and report it if it repeats'
full="dispatch a full night of $file on main, not the scan alone, and when it is green release a commit that has that night's commit in its history"
mend="Run its jobs that did not pass again, and the release once they are green; or $full"
none_read() {
  [ "$night" = newest ] || return 0
  about='No night was judged' todo=$again
}
none_read

err=$(mktemp)
trap 'rm -f "$err"' EXIT
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 200 "$err" | LC_ALL=C tr -c ' -~' ' '; }

# Every run of the commit $1, a line of JSON each. A list that is not whole is red: a run left out could be
# the newest. With $1 empty, the newest WALK runs of each event, whatever their commit: the newest WALK of
# the two together are among them. GitHub lists a workflow's runs from the newest.
list_runs() {
  local ev body one at='' query="per_page=$WALK"
  [ -z "$1" ] || at=" at $1" query="head_sha=$1&per_page=100"
  runs=''
  for ev in schedule workflow_dispatch; do
    body=$(ask "repos/$REPO/actions/workflows/$file/runs?event=$ev&branch=main&$query") ||
      refuse "asking GitHub for the $ev runs of $file on main$at, for the jobs $named: $(asked)"
    one=$(jq -c -s --arg at "$1" --arg ev "$ev" --argjson walk "$WALK" '
      if $at == "" then map(.total_count |= if type == "number" and . > $walk then $walk else . end) else . end
      | if length == 1 and (.[0] | type == "object" and (.workflow_runs | type == "array") and .total_count == (.workflow_runs | length))
      then .[0].workflow_runs[]
        | (if $at == "" then .head_sha else $at end) as $sha
        | if .head_sha == $sha and .head_branch == "main" and .event == $ev
            and (.id | type == "number") and (.created_at | type == "string") and (.status | type == "string")
            and (.run_attempt | type == "number" and . >= 1)
          then {id, created_at, event, status, run_attempt, head_sha, conclusion}
          else error("a run that was not asked for") end
      else error("not the whole list") end' <<<"$body" 2>/dev/null) ||
      refuse "GitHub's answer for the $ev runs of $file on main$at is not a whole list of those runs alone, so the jobs $named were not read"
    runs+="$one"$'\n'
  done
}

# in_history: is the commit $1 in the history of the tag's? Page 2 of one commit a page leaves the changed
# files out of GitHub's answer. Sets has to yes or no; fails when GitHub does, or its answer says neither.
in_history() {
  local body
  : >"$err"
  body=$(ask "repos/$REPO/compare/$1...$SHA?per_page=1&page=2") || return 1
  has=$(jq -r -s --arg night "$1" 'if length != 1 then error("not one answer") else .[0] end
    | if (.status == "ahead" or .status == "identical") and .merge_base_commit.sha == $night then "yes"
      elif .status == "behind" or .status == "diverged" then "no"
      else error("no status this script knows") end' <<<"$body" 2>/dev/null)
}

# The walk. Without "newest" its first run is the one judged, and nothing is passed over but a first
# attempt that has not completed.
from=commit passed=''
list_runs "$SHA"
while :; do
  pick=$(jq -r -s --arg night "$night" --argjson walk "$WALK" --argjson passed "[$passed]" 'sort_by([.created_at, .id]) | reverse
    | if $night == "newest" then .[:$walk] else . end
    | map(select(.status == "completed" or .run_attempt > 1))
    | map(select(.id | IN($passed[]) | not))
    | if length == 0 then "" else .[0] | "\(.id) \(.event) \(.status) \(.run_attempt) \(.created_at) \(.head_sha) \(.conclusion)" end' <<<"$runs") ||
    refuse "the runs of $file at $SHA could not be ordered, so the jobs $named were not read"
  if [ -z "$pick" ] && [ "$night" = newest ]; then
    at=" on main"
    [ "$from" = main ] || at+=" at $SHA"
    todo="To go on, $full"
    [ "$(grep -c . <<<"$runs")" -lt "$WALK" ] ||
      refuse "none of the newest $WALK runs of $file$at is a full night that has completed, and no older one is looked for, so the jobs $named were not read"
    [ "$from" = commit ] ||
      refuse "no scheduled or dispatched run of $file on main is a full night that has completed, so the jobs $named were not read"
    none_read
    from=main
    list_runs ''
    continue
  fi
  [ -n "$pick" ] ||
    refuse "no scheduled or dispatched run of $file on main at $SHA has completed, so the jobs $named were not read"
  read -r id ev status attempt at commit ended <<<"$pick"
  if [ "$night" = newest ]; then
    [[ $commit =~ ^[0-9a-f]{40}$ ]] || refuse "run $id ($ev) of $file names no commit, so the jobs $named were not read"
    night_age "$at" || refuse "run $id ($ev) of $file at $commit was created at a time that cannot be read, so the jobs $named were not read"
    # shellcheck disable=SC2154 # night_age sets age
    about="The night read is run $id at $commit, created $at, $((age / 3600)) hours ago" todo='Wait for it to end, and run the release again'
  fi
  [ "$status" = completed ] ||
    refuse "run $id ($ev) of $file at $commit is being run again (attempt $attempt, $status), so the jobs $named were not read"

  [ -z "$about" ] || todo=$again
  read_jobs "$id" nightly-jobs
  # shellcheck disable=SC2154 # read_jobs sets unread, and listed
  case $? in
  0) ;;
  1) refuse "reading the jobs of run $id of $file, $unread, for the jobs $named: $(asked)" ;;
  *) refuse "the jobs of run $id of $file cannot be judged, so the jobs $named were not read: $unread" ;;
  esac

  # A unit job, as a caller names it: "unit <domain>", or "<calling job> / unit <domain>". The last part of
  # the name alone is judged: a calling job named unit would otherwise make its gate one. A run with no
  # unit job at all is of a workflow that does not call go-nightly.
  units=$(jq -c '
    [ .jobs[] | .name as $name | ($name | split(" / ")) as $parts | select($parts[-1] | startswith("unit "))
      | {call: ($parts[:-1] | join(" / ")), conclusion} ]' <<<"$listed") ||
    refuse "the unit jobs of run $id of $file could not be judged, so the jobs $named were not read"
  [ "$night" = newest ] || break

  quiet=$(jq -r -s '.[0] as $units | .[1].jobs as $jobs
    | ($units | length > 0 and all(.[]; .conclusion == "skipped"))
      and ($units | map(.call) | unique | all(.[]; (if . == "" then "gate" else . + " / gate" end) as $gate
        | [$jobs[] | select(.name == $gate)] | length == 1 and .[0].conclusion == "success"))' <<<"$units"$'\n'"$listed") ||
    refuse "whether run $id of $file is a quiet night could not be judged, so the jobs $named were not read"
  if [ "$quiet" = true ]; then
    # A job named may stand beside the call to go-nightly and run in a quiet night too.
    ill=$(jq -r --argjson want "$want" '
      [ .jobs[] | select((.name | IN($want[])) and .conclusion != "success" and .conclusion != "skipped")
        | "has the job \(.name | @json) ended \(.conclusion)" ] | first // ""' <<<"$listed") ||
      refuse "the jobs of run $id of $file could not be judged against $named"
    todo=$mend
    [ -z "$ill" ] || refuse "run $id ($ev) of $file at $commit $ill"
    echo "go-release: nightly-jobs: passed over run $id ($ev) of $file, $at, at $commit: it ran no unit job, and its gate is green"
    passed+="${passed:+,}$id"
    none_read
    continue
  fi

  if [ "$from" = main ]; then
    todo="To go on, $full"
    [ "$age" -le "$night_max" ] ||
      refuse "the newest full night of $file on main, run $id ($ev), was created more than two days ago, so the jobs $named were not read"
    todo=$again
    in_history "$commit" || refuse "whether $commit is in the history of $SHA could not be read, so the jobs $named were not read: $(asked)"
    todo="Release a commit that has $commit in its history, or wait for the next night and do so with its commit"
    [ "$has" = yes ] ||
      refuse "the newest full night of $file on main, run $id ($ev), ran at $commit, which is not in the history of the tag's commit $SHA, so the jobs $named were not read"
  fi
  todo=$mend
  [ "$ended" != cancelled ] || refuse "run $id ($ev) of $file at $commit was cancelled, so the jobs $named were not read"
  break
done

idle=$(jq -r '
  group_by(.call)
  | map(select(all(.[]; .conclusion != "success" and .conclusion != "failure"))
      | .[0].call | if . == "" then "no calling job" else @json end)
  | join(", ")' <<<"$units") || refuse "the unit jobs of run $id of $file could not be judged, so the jobs $named were not read"
[ -z "$idle" ] ||
  refuse "run $id ($ev) of $file at $commit ran no unit job to its end ($idle), so it is no full nightly and the jobs $named were not read"

said=$(jq -r --argjson want "$want" '
  [ $want[] as $name | [.jobs[] | select(.name == $name)] as $found
    | if ($found | length) == 0 then "has no job named \($name | @json)"
      elif ($found | length) > 1 then "has \($found | length) jobs named \($name | @json)"
      elif $found[0].status != "completed" then "has the job \($name | @json) not completed: \($found[0].status)"
      elif $found[0].conclusion != "success" then "has the job \($name | @json) ended \($found[0].conclusion)"
      else empty end ]
  | first // "passed"' <<<"$listed") || refuse "the jobs of run $id of $file could not be judged against $named"
[ "$said" = passed ] || refuse "run $id ($ev) of $file at $commit $said"

where="the tag's commit"
[ "$from" = commit ] || where="$commit, $((age / 3600)) hours ago, in the tag's history"
echo "go-release: nightly-jobs: run $id ($ev) of $file, $at, at $commit: passed: $named"
summary "- nightly-jobs: passed in run $id ($ev) of $file, $at, at $where: $named"
exit 0
