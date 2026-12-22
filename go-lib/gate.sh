#!/usr/bin/env bash
# gate: the call's last job, one result for every job in it. Red when any job failed, was cancelled,
# or was skipped while the plan said it should run; the plan's "run" object is the one every job's if:
# reads, so "expected" and "ran" come from the same place. Its page: docs/go-lib.md, "Jobs" and
# "Failure messages". An Intel macOS leg is report-only: it is not among gate's needs, so it is never
# read here.
#
# In (environment): NEEDS (toJSON(needs) of the gate job), RUN (the plan's run object, empty when
# changes did not run), DRAFT_SKIP (true when the call skipped changes because the pull request is a
# draft that is not labelled ci:full), HUNT (non-empty on a hunt).
# Out: gate=success or gate=failure to $GITHUB_OUTPUT, one line per job, exit 1 on failure.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

reds=()
finish() {
  if [ "${#reds[@]}" -eq 0 ]; then
    out gate success
    echo "gate: green"
    exit 0
  fi
  out gate failure
  for r in "${reds[@]}"; do
    echo "::error title=go-lib::$r"
    summary "$r"
  done
  exit 1
}

jq -e 'type == "object"' >/dev/null 2>&1 <<<"${NEEDS:-}" || {
  reds+=("gate: needs is not a JSON object")
  finish
}
result() { jq -r --arg j "$1" '.[$j].result // "absent"' <<<"$NEEDS"; }

if [ -n "${HUNT:-}" ]; then
  reds+=("gate: hunt: a hunt's verdict is always red")
fi

# modules, the private modules' fetch, is judged first and by itself: skipped when the call names none
# (or on a draft), and red otherwise unless it succeeded. Changes, which needs it, is skipped when it
# fails, so the reason is named here.
case $(result modules) in
success | skipped | absent) ;;
cancelled) reds+=("gate: modules was cancelled") ;;
*) reds+=("gate: modules failed: the private modules could not be fetched") ;;
esac

changes=$(result changes)
if [ "$changes" = skipped ] && [ "${DRAFT_SKIP:-false}" = true ]; then
  echo "gate: a draft runs public-text alone, and changes was skipped as a draft"
  finish
fi
case $changes in
success) ;;
cancelled) reds+=("gate: changes was cancelled") ;;
skipped) reds+=("gate: changes was skipped, and the pull request is not a draft") ;;
*) reds+=("gate: changes failed") ;;
esac
[ "$changes" = success ] || finish

jq -e 'type == "object"' >/dev/null 2>&1 <<<"${RUN:-}" || {
  reds+=("gate: changes gave no plan")
  finish
}

# A job among gate's needs that the plan leaves out reads its if: as null and is skipped, unjudged.
unplanned=$(jq -r --argjson run "$RUN" 'keys[] | select(. != "changes" and . != "modules") | select(. as $k | $run | has($k) | not)' <<<"$NEEDS") || {
  reds+=("gate: needs and changes' plan could not be read together")
  finish
}
while IFS= read -r job; do
  [ -n "$job" ] && reds+=("gate: $job is among gate's needs, and changes' plan does not name it")
done < <(tr -d '\r' <<<"$unplanned")

# why names the changes output that orders a job.
why() {
  case $1 in
  unit | os-leg | os-leg-macos | race | race-macos) echo "test=true" ;;
  extra-check | extra-check-macos) echo "test=true, or a change under an entry's paths" ;;
  deps-leg | deps-leg-macos) echo "cgo: true and vuln-goos, a leg for its system" ;;
  workflow-lint) echo "full=true" ;;
  build-matrix) echo "targets=[...]" ;;
  hunt) echo "run=<test>" ;;
  leaks) echo "leaks=true (the leak scan, on a pull request or a push)" ;;
  gragas) echo "skip=false (anything but a changelog, .changes or an image)" ;;
  *) echo "$1=true" ;;
  esac
}

while IFS=$'\t' read -r job want; do
  got=$(result "$job")
  if [ "$want" = true ]; then
    case $got in
    success) echo "gate: $job: success" ;;
    skipped) reds+=("gate: $job was skipped, but changes said $(why "$job")") ;;
    cancelled) reds+=("gate: $job was cancelled") ;;
    absent) reds+=("gate: $job is not among gate's needs") ;;
    *) reds+=("gate: $job failed") ;;
    esac
  else
    case $got in
    skipped | success) echo "gate: $job: $got, not ordered" ;;
    cancelled) reds+=("gate: $job was cancelled") ;;
    absent) reds+=("gate: $job is not among gate's needs") ;;
    *) reds+=("gate: $job failed") ;;
    esac
  fi
done < <(jq -r 'to_entries[] | "\(.key)\t\(.value)"' <<<"$RUN" | tr -d '\r')

if [ "${#reds[@]}" -eq 0 ] && [ "$(jq -r '[.[] | select(. == true)] | length' <<<"$RUN")" = 0 ]; then
  echo "gate: nothing to build, lint or test, on changes' word"
fi
finish
