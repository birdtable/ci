#!/usr/bin/env bash
# verdict's own rules, run before alls-green judges the jobs' results. See docs/verdict.md.
#
# In (environment): NEEDS, the needs object (toJSON(needs)); MAY_SKIP, a JSON list of the job ids
# the caller lets be skipped; SKIP, the JSON list of job ids the changes job ordered skipped, or
# empty when no changes job ran; HUNT, non-empty on a hunt dispatch.
# Out: allowed-skips=<JSON list> to $GITHUB_OUTPUT (stdout when unset), one line per skipped job
# with why, and exit 1 with a ::error line when a rule here makes the run red.
set -euo pipefail

red() {
  echo "::error title=verdict::$*"
  exit 1
}

# A hunt dispatch runs named tests to see a guard go red, so it proves nothing about the tree. A
# green verdict at the head it ran on would stand for a whole run, so it is red whatever its jobs
# end as. The value is not echoed: it is the dispatch's free text.
if [ -n "${HUNT:-}" ]; then
  red "a hunt dispatch gives no verdict: it is red whatever its jobs end as"
fi

# Job ids are [A-Za-z_][A-Za-z0-9_-]*; anything else in a list is refused, so no name can carry a
# newline or a workflow command into the log or the output file.
id_list='type == "array" and all(.[]; type == "string" and test("^[A-Za-z_][A-Za-z0-9_-]*$"))'

jq -e 'type == "object"' >/dev/null 2>&1 <<<"${NEEDS:-}" ||
  red "needs is not a JSON object: pass needs: \${{ toJSON(needs) }}"

may_skip=${MAY_SKIP:-[]}
jq -e "$id_list" >/dev/null 2>&1 <<<"$may_skip" ||
  red "may-skip is not a JSON list of job ids, e.g. '[\"test\"]'"

unknown=$(jq -r --argjson needs "$NEEDS" '[.[] | select($needs[.] == null)] | join(", ")' <<<"$may_skip")
[ -z "$unknown" ] || red "may-skip names a job that is not in needs: $unknown"

if [ -n "${SKIP:-}" ]; then
  jq -e "$id_list" >/dev/null 2>&1 <<<"$SKIP" ||
    red "skip is not a JSON list of job ids: pass the changes job's skip output as it is"
  # A skip is allowed only where the caller allows it and changes ordered it.
  allowed=$(jq -c --argjson skip "$SKIP" '[.[] | select(. as $j | $skip | index($j))]' <<<"$may_skip")
else
  allowed=$(jq -c '.' <<<"$may_skip")
fi

jq -r --argjson allowed "$allowed" --argjson may "$may_skip" --arg changes "${SKIP:+yes}" '
  to_entries[] | select(.value.result == "skipped") | .key as $j |
  if ($allowed | index($j)) then
    "\($j): skipped, allowed: in may-skip\(if $changes == "yes" then ", and changes ordered it skipped" else "" end)"
  elif ($may | index($j)) then
    "\($j): skipped, and should have run: changes did not order it skipped"
  else
    "\($j): skipped, and should have run: not in may-skip"
  end' <<<"$NEEDS"

echo "allowed-skips=$allowed" >>"${GITHUB_OUTPUT:-/dev/stdout}"
