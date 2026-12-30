#!/usr/bin/env bash
# go-lib's own line over one job's go test -json events: when go test hit its -timeout (the binary
# panics "test timed out after <d>"), one red line that names the job, the scaled timeout's label and
# the packages it stopped. The text is looked for anywhere in an output, since go test -json joins the
# panic to a line a test left with no end. It counts only when the package's run holding it did not end
# pass (or skip): it failed, or never ended. So a passing test that quotes the text is not red. A match
# with no Go duration after it is no timeout. Every other rule over the events is actions/test-counts', which the job
# runs next. Its page: docs/go-lib.md, "Failure messages".
#
# In (environment): CI_TEST_JSON (the events; other lines are passed over), JOB, LABEL
# ("<test-timeout> × <scale> on <runner>").
# Out: one ::error line and a summary line, and exit 1, when go test timed out; nothing otherwise.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# The duration is read from a test's output. Where that output is held back, the line gives TIMEOUT instead.
hold=false all=false
if holds_fuzz; then
  hold=true
  [ -z "${TASK:-}" ] || all=true
fi

line=$(jq -R -n -r --arg job "${JOB:-unit}" --arg label "${LABEL:-}" --argjson hold "$hold" --argjson all "$all" \
  --arg timeout "${TIMEOUT:-600s}" "$name_defs"'
  # open: each package whose run has printed the text and has not ended, with the duration; late: those stopped;
  # fuzz: each package with a fuzz target among its tests.
  reduce (inputs | fromjson? | select(type == "object" and (.Package | type) == "string")) as $e ({open: {}, late: [], fuzz: {}};
    if ($e.Test // "" | tostring | startswith("Fuzz")) then .fuzz[$e.Package] = true else . end
    | if $e.Action == "output" then
      (($e.Output // "" | tostring | capture("panic: test timed out after (?<d>([0-9.]+(ms|us|µs|ns|h|m|s))+)")).d // null) as $d
      | if $d == null then . else .open[$e.Package] = {p: $e.Package, d: $d} end
    elif $e.Test == null and ($e.Action | IN("start", "pass", "fail", "skip")) then
      (if $e.Action | IN("start", "fail") then .late += [.open[$e.Package] // empty] else . end)
      | del(.open[$e.Package])
    else . end)
  | .fuzz as $fuzz
  | .late + [.open[]]
  | if length == 0 then empty
    else (if $all or ($hold and any(.[]; $fuzz[.p])) then $timeout else .[0].d end) as $d
    | "unit: deadline: \($job) passed \($d) (\($label)): \(map(.p | if $hold then pkg else . end) | unique | join(" "))"
    end' "${CI_TEST_JSON:?}" 2>/dev/null | tr -d '\r')

if [ -n "$line" ]; then
  summary "$line"
  red "$line"
fi
