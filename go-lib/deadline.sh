#!/usr/bin/env bash
# go-lib's own line over one job's go test -json events: when go test hit its -timeout (the binary
# panics "test timed out after <d>"), one red line that names the job, the scaled timeout's label and
# the packages it stopped. Every other rule over the events is actions/test-counts', which the job
# runs next. Its page: docs/go-lib.md, "Failure messages".
#
# In (environment): CI_TEST_JSON (the events; other lines are passed over), JOB, LABEL
# ("<test-timeout> × <scale> on <runner>").
# Out: one ::error line and a summary line, and exit 1, when go test timed out; nothing otherwise.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

line=$(jq -R -n -r --arg job "${JOB:-unit}" --arg label "${LABEL:-}" '
  [inputs | fromjson? | select(type == "object" and (.Package | type) == "string" and .Action == "output"
    and ((.Output // "") | test("^panic: test timed out after ")))]
  | if length == 0 then empty
    else "unit: deadline: \($job) passed \(.[0].Output | capture("after (?<d>[^ \n]+)").d) (\($label)): \(map(.Package) | unique | join(" "))"
    end' "${CI_TEST_JSON:?}" 2>/dev/null | tr -d '\r')

if [ -n "$line" ]; then
  summary "$line"
  red "$line"
fi
