#!/usr/bin/env bash
# The 10-minute job budget, reported and never enforced: each job prints its time, and one over budget
# adds a line to the summary, which the weekly sweep lists. Its page: docs/go-lib.md, "The 10-minute
# job budget".
#
# In (environment): JOB, JOB_START (epoch second), NOW (epoch second; the clock when unset).
# Out: "budget: <job> took <duration>"; "minutes: <job> <duration>" in the summary; and, when it is
# over, "budget: <job> took <duration> (budget 10m)" in the summary too. Always exit 0.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

took=$((${NOW:-$(date +%s)} - ${JOB_START:-$(date +%s)}))
[ "$took" -ge 0 ] || took=0
if [ "$took" -ge 3600 ]; then
  d="$((took / 3600))h$((took % 3600 / 60))m$((took % 60))s"
elif [ "$took" -ge 60 ]; then
  d="$((took / 60))m$((took % 60))s"
else
  d="${took}s"
fi
echo "budget: ${JOB:-job} took $d"
# Every job's time in the summary too, under its own name: the weekly sweep lists the budget lines alone.
summary "minutes: ${JOB:-job} $d"
if [ "$took" -gt 600 ]; then
  echo "budget: ${JOB:-job} took $d (budget 10m)"
  summary "budget: ${JOB:-job} took $d (budget 10m)"
fi
exit 0
