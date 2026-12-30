#!/usr/bin/env bash
# release-nightly-jobs: go-release.yml's read of jobs of the caller's nightly that must have passed at
# the tag's commit, when nightly-jobs names them. Its page: docs/go-release.md, "nightly-jobs".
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
# In (environment): GH_TOKEN (actions: read), REPO (owner/name), SHA (the tag's commit), NIGHTLY_JOBS
# ({"workflow": "<file>", "jobs": ["<a job's full name>", ...]}).
# Out: a line in the job summary. Red, with one ::error line, on any doubt: the tag fails closed.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/run-jobs.sh
. "$(dirname "${BASH_SOURCE[0]}")/run-jobs.sh"

refuse() {
  summary "- nightly-jobs: red: $*"
  red "go-release: nightly-jobs: refused: $*"
}

: "${REPO:?}" "${SHA:?}" "${NIGHTLY_JOBS:?}"

# The value is judged whole before GitHub is asked anything. It is never printed: it could hold a line
# of its own.
why=$(jq -r -s '
  if length != 1 or (.[0] | type != "object") then "it is not one JSON object"
  else .[0]
    | if keys != ["jobs", "workflow"] then "its keys are not workflow and jobs alone"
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

err=$(mktemp)
trap 'rm -f "$err"' EXIT
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 200 "$err" | LC_ALL=C tr -c ' -~' ' '; }

# Every run of the commit, a line of JSON each. A list that is not whole is red: a run left out could be
# the newest.
runs=''
for ev in schedule workflow_dispatch; do
  body=$(ask "repos/$REPO/actions/workflows/$file/runs?event=$ev&branch=main&head_sha=$SHA&per_page=100") ||
    refuse "asking GitHub for the $ev runs of $file on main at $SHA, for the jobs $named: $(asked)"
  one=$(jq -c -s --arg sha "$SHA" --arg ev "$ev" '
    if length == 1 and (.[0] | type == "object" and (.workflow_runs | type == "array") and .total_count == (.workflow_runs | length))
    then .[0].workflow_runs[]
      | if .head_sha == $sha and .head_branch == "main" and .event == $ev
          and (.id | type == "number") and (.created_at | type == "string") and (.status | type == "string")
          and (.run_attempt | type == "number" and . >= 1)
        then {id, created_at, event, status, run_attempt}
        else error("a run that was not asked for") end
    else error("not the whole list") end' <<<"$body" 2>/dev/null) ||
    refuse "GitHub's answer for the $ev runs of $file on main at $SHA is not a whole list of those runs alone, so the jobs $named were not read"
  runs+="$one"$'\n'
done

pick=$(jq -r -s 'sort_by([.created_at, .id]) | reverse
  | map(select(.status == "completed" or .run_attempt > 1))
  | if length == 0 then "" else .[0] | "\(.id) \(.event) \(.status) \(.run_attempt) \(.created_at)" end' <<<"$runs") ||
  refuse "the runs of $file at $SHA could not be ordered, so the jobs $named were not read"
[ -n "$pick" ] ||
  refuse "no scheduled or dispatched run of $file on main at $SHA has completed, so the jobs $named were not read"
read -r id ev status attempt at <<<"$pick"
[ "$status" = completed ] ||
  refuse "run $id ($ev) of $file at $SHA is being run again (attempt $attempt, $status), so the jobs $named were not read"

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
idle=$(jq -r '
  [ .jobs[] | .name as $name | ($name | split(" / ")) as $parts | select($parts[-1] | startswith("unit "))
    | {call: ($parts[:-1] | join(" / ")), conclusion} ]
  | group_by(.call)
  | map(select(all(.[]; .conclusion != "success" and .conclusion != "failure"))
      | .[0].call | if . == "" then "no calling job" else @json end)
  | join(", ")' <<<"$listed") || refuse "the unit jobs of run $id of $file could not be judged, so the jobs $named were not read"
[ -z "$idle" ] ||
  refuse "run $id ($ev) of $file at $SHA ran no unit job to its end ($idle), so it is no full nightly and the jobs $named were not read"

said=$(jq -r --argjson want "$want" '
  [ $want[] as $name | [.jobs[] | select(.name == $name)] as $found
    | if ($found | length) == 0 then "has no job named \($name | @json)"
      elif ($found | length) > 1 then "has \($found | length) jobs named \($name | @json)"
      elif $found[0].status != "completed" then "has the job \($name | @json) not completed: \($found[0].status)"
      elif $found[0].conclusion != "success" then "has the job \($name | @json) ended \($found[0].conclusion)"
      else empty end ]
  | first // "passed"' <<<"$listed") || refuse "the jobs of run $id of $file could not be judged against $named"
[ "$said" = passed ] || refuse "run $id ($ev) of $file at $SHA $said"

echo "go-release: nightly-jobs: run $id ($ev) of $file, $at, at $SHA: passed: $named"
summary "- nightly-jobs: passed in run $id ($ev) of $file, $at, at the tag's commit: $named"
exit 0
