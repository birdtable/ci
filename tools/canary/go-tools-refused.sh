#!/usr/bin/env bash
# canary.yml's go-tools job: its call of go-tools.yml on a pull request was refused, by name, before the
# caller's code was fetched. Its page: docs/canary.md.
#
# In (environment): RESULT, the call's result; REPO and RUN_ID, this run; GH_TOKEN, which reads the run's
# jobs and their annotations. go-tools.yml has no output, so the run itself is read.
# Out: one line per broken expectation, and exit 1 on any.
set -euo pipefail

job='go-tools-refused, red by design / write'
refusal='a push to main, with prepare and tools-bin'
says="go-tools: the event is 'pull_request', not a push, so nothing runs"

bad=0
want() {
  echo "::error title=canary::go-tools-refused: $*"
  bad=$((bad + 1))
}

[ "$RESULT" = failure ] || want "want failure, got '$RESULT'"

# The call's one job, from the run's list, 30 a page: GitHub answers 502 to 100 jobs of a large run.
jobs=$(gh api --paginate "repos/$REPO/actions/runs/$RUN_ID/jobs?filter=latest&per_page=30") ||
  { want "the run's jobs could not be read"; exit 1; }
found=$(jq -c -s --arg n "$job" '[.[].jobs[] | select(.name == $n)]' <<<"$jobs")
[ "$(jq length <<<"$found")" = 1 ] || { want "want one job named '$job', got $(jq length <<<"$found")"; exit 1; }

# Red at the refusal, and none of the steps that touch the caller's code ran.
step() { jq -r --arg s "$1" '[.[0].steps[] | select(.name == $s) | .conclusion] | join(",")' <<<"$found"; }
got=$(step "$refusal")
[ "$got" = failure ] || want "want the step '$refusal' red, got '$got'"
for s in "check out the run's own commit" 'set up Go, the cache (read) and the tools' prepare 'write the shared tools'; do
  got=$(step "$s")
  [ "$got" = skipped ] || want "want the step '$s' skipped, got '$got'"
done

# And for its reason, in its own words.
notes=$(gh api "repos/$REPO/check-runs/$(jq -r '.[0].id' <<<"$found")/annotations") ||
  { want "the job's annotations could not be read"; exit 1; }
jq -e --arg m "$says" 'any(.[]; .annotation_level == "failure" and .message == $m)' >/dev/null <<<"$notes" ||
  want "want the error '$says', got $(jq -c '[.[].message]' <<<"$notes")"

[ "$bad" -eq 0 ] || exit 1
echo "canary: go-tools on a pull request: refused, and nothing of the caller's was fetched: $says"
