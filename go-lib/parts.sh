#!/usr/bin/env bash
# parts: the job that checks a domain split by parts=N. Each part left a record of the tests it listed
# and ran (part.sh); between them the parts of one job must have run every listed test once. Its page:
# docs/go-lib.md, "parts: a domain in N jobs". os-report is report-only, and is not checked.
#
# In (environment): UNIT_JOBS, LEG_JOBS and RACE_JOBS, the plan's unit, legs and race matrices; RECORDS,
# the folder of the parts' records.
# Out: one line a job in the log and the job summary, with its parts' passed, failed and skipped counts
# summed; exit 1, with an ::error line each, on a part with no record, parts that listed different
# tests, or a test run no times or more than once.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

records() {
  local f
  for f in "${RECORDS:?}"/*.json; do
    [ ! -f "$f" ] || cat "$f"
  done
}

lines=$(records | jq -r -s --argjson unit "${UNIT_JOBS:-[]}" --argjson legs "${LEG_JOBS:-[]}" \
  --argjson race "${RACE_JOBS:-[]}" '
  def shown: tostring | gsub("[^ -~]"; "?");
  def names: (.[:10] | map("\(.[0] | shown) \(.[1] | shown)") | join(", "))
    + (if length > 10 then ", and \(length - 10) more" else "" end);
  . as $records
  | [($unit[] | . + {kind: "unit"}), ($legs[] | . + {kind: "os-leg"}), ($race[] | . + {kind: "race"})]
  | map(select(.parts != null)) | group_by([.kind, .runner, .domain])[]
  | .[0] as $job
  | "\($job.kind) \($job.runner) \($job.domain)" as $name
  | [$records[] | select(.kind == $job.kind and .runner == $job.runner and .domain == $job.domain)] as $r
  | [range(1; $job.parts + 1) | . as $i | select(all($r[]; .part != $i))] as $missing
  | if $missing != [] then
      "red\tparts: \($name): no record of part \($missing | map(tostring) | join(", ")) of \($job.parts): that part did not finish its tests"
    elif ($r | map(.listed | sort) | unique | length) != 1 then
      "red\tparts: \($name): its parts listed different tests, so no split of them holds"
    else
      ($r[0].listed | sort) as $listed
      | ([$r[].ran[]] | sort) as $ran
      | ($listed - $ran) as $never
      | [$ran | group_by(.)[] | select(length > 1) | .[0]] as $twice
      | (($ran | unique) - $listed) as $unlisted
      | (if $never != [] then "red\tparts: \($name): ran in no part (\($never | length)): \($never | names)" else empty end),
        (if $twice != [] then "red\tparts: \($name): ran more than once (\($twice | length)): \($twice | names)" else empty end),
        (if $unlisted != [] then "red\tparts: \($name): ran and was not listed (\($unlisted | length)): \($unlisted | names)" else empty end),
        "ok\tparts: \($name): \($job.parts) parts, \($listed | length) tests listed, \($ran | length) runs: \([$r[].passed] | add) passed, \([$r[].failed] | add) failed, \([$r[].skipped] | add) skipped"
    end' | tr -d '\r')

[ -n "$lines" ] || red "parts: the plan names this job, and no test job of it is in parts"
while IFS=$'\t' read -r kind line; do
  if [ "$kind" = red ]; then
    bad "$line"
  else
    echo "$line"
    summary "$line"
  fi
done <<<"$lines"
exit "$failed"
