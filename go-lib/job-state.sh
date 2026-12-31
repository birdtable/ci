#!/usr/bin/env bash
# job-state: the last thing a unit or os-leg job does before its record is uploaded. It writes the job's own
# state into the record, so that the parts job takes a runner's test times only when every job of that
# runner passed (docs/go-nightly.md). A job with no record, such as one not cut into parts, gets a record of
# kind, runner and state alone, which the parts check does not count. Not seen: a job with no parts that ended
# before go-lib was checked out, or whose record could not be uploaded.
#
# In (environment): STATE, job.status; RECORD, the job's record; PART_KIND and PART_RUNNER, which name it.
set -euo pipefail
record=${RECORD:?}
mkdir -p "$(dirname "$record")"
if [ -f "$record" ]; then
  jq -c --arg state "${STATE:?}" '. + {state: $state}' "$record" >"$record.new"
  mv "$record.new" "$record"
else
  jq -n -c --arg kind "${PART_KIND:?}" --arg runner "${PART_RUNNER:?}" --arg state "${STATE:?}" \
    '{kind: $kind, runner: $runner, state: $state}' >"$record"
fi
