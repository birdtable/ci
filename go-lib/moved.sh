#!/usr/bin/env bash
# moved: has main moved since the last night that tested it? go-nightly.yml's changes job asks this
# first, and an unmoved night runs the vulnerability scan alone (deps). Its page: docs/go-nightly.md,
# "When main has not moved".
#
# A night is unmoved when an earlier run of the same workflow file, on a schedule or a dispatch, on
# main, of this repository's own code, at this same commit, got as far as its unit jobs and they
# finished green or red: that run tested this commit, and tonight would test it again. Anything else
# is moved: no such run, a run cancelled before its tests ended, or any answer from GitHub that cannot
# be read, so a question GitHub fails to answer runs the night rather than skipping it. A caller's
# scan-only: true is answered first, unmoved, on any event: the run is the vulnerability scan alone. It
# runs no unit job, so no later night counts it as a test of the commit. Otherwise a dispatch, a
# canary (TARGET_REPOSITORY) and only-if-moved: false always run. The jobs of the newest seven
# earlier runs at the commit are read, and no more: an unmoved main is tested again about once a week,
# since six unmoved nights hold no unit job. run-jobs.sh reads a run's jobs, 30 a page and 300 at most,
# since GitHub answers HTTP 502 to 100 jobs of a large run: a page that fails, or a list that is not
# surely whole, is moved.
#
# In (environment): EVENT (github.event_name), SCAN_ONLY and ONLY_IF_MOVED (true or false), TARGET_REPOSITORY,
# REPO (github.repository), WORKFLOW_REF (github.workflow_ref, the caller's file, as
# owner/name/.github/workflows/nightly.yml@refs/heads/main), SHA (the commit tonight tests), RUN_ID
# (github.run_id), GH_TOKEN (actions: read).
# Out: moved=true or moved=false to $GITHUB_OUTPUT, and one "moved: ..." line saying why.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/run-jobs.sh
. "$(dirname "${BASH_SOURCE[0]}")/run-jobs.sh"

answer() { # $1 true or false, $2 why
  out moved "$1"
  echo "moved: $1: $2"
  summary "moved: $1: $2"
  exit 0
}

case ${SCAN_ONLY:-false} in
true) answer false "scan-only: the vulnerability scan alone" ;;
false) ;;
*) red "go-lib: refused: scan-only is not true or false" ;;
esac
case ${ONLY_IF_MOVED:-true} in
true) ;;
false) answer true "only-if-moved is false, so every night runs in full" ;;
*) red "go-lib: refused: only-if-moved is not true or false" ;;
esac
[ -z "${TARGET_REPOSITORY:-}" ] || answer true "the canary runs another repository's tree"
[ "${EVENT:-}" = schedule ] || answer true "a ${EVENT:-run with no event} runs in full"

sha=${SHA:-}
[[ $sha =~ ^[0-9a-f]{40}$ ]] || answer true "the commit '$sha' is not 40 hex, so nothing is looked up"
[[ ${REPO:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || answer true "the repository is not owner/name"
[[ ${RUN_ID:-} =~ ^[0-9]+$ ]] || answer true "the run id is not a number"
# The caller's file, from github.workflow_ref: owner/name/<path>@<ref>.
file=${WORKFLOW_REF:-}
file=${file%%@*}
file=${file#"$REPO"/}
[[ $file =~ ^\.github/workflows/[A-Za-z0-9_.-]+\.ya?ml$ ]] ||
  answer true "the workflow file is not known from github.workflow_ref, so nothing is looked up"

err=$(mktemp)
trap 'rm -f "$err"' EXIT
ask() { gh api "$1" 2>"$err" </dev/null; }
asked() { head -c 200 "$err" | LC_ALL=C tr -c ' -~' ' '; }

if ! runs=$(ask "repos/$REPO/actions/workflows/${file##*/}/runs?head_sha=$sha&branch=main&per_page=100"); then
  answer true "GitHub did not list ${file##*/}'s runs of $sha, so the night runs: $(asked)"
fi
# The earlier runs of this file at this commit that could have tested it, newest first.
ids=$(jq -r --arg repo "$REPO" --arg sha "$sha" --arg file "$file" --argjson me "$RUN_ID" '
  .workflow_runs // error("no runs") | .[]
  | select(.id != $me and .head_sha == $sha and .path == $file and .head_branch == "main")
  | select(.event == "schedule" or .event == "workflow_dispatch")
  | select((.repository.full_name // "") == $repo and (.head_repository.full_name // "") == $repo)
  | select(.status == "completed")
  | .id | select(type == "number") | tostring' <<<"$runs" 2>/dev/null) ||
  answer true "GitHub's list of ${file##*/}'s runs could not be read, so the night runs"

n=0
for id in $ids; do
  n=$((n + 1))
  [ "$n" -le 7 ] || break
  read_jobs "$id" moved
  # shellcheck disable=SC2154 # read_jobs sets unread, and listed below
  case $? in
  0) ;;
  1) answer true "GitHub did not list run $id's jobs, $unread, so the night runs: $(asked)" ;;
  *) answer true "run $id's jobs cannot be judged, so the night runs: $unread" ;;
  esac
  # A unit job, as the caller names it: "unit <domain>", or "<caller job> / unit <domain>".
  tested=$(jq -r '[.jobs[]? | select(.name | test("(^| / )unit ")) | select(.conclusion == "success" or .conclusion == "failure")] | length' \
    <<<"$listed" 2>/dev/null) || tested=0
  if [[ $tested =~ ^[0-9]+$ ]] && [ "$tested" -gt 0 ]; then
    answer false "run $id tested $sha already, and main has not moved since"
  fi
  echo "moved: run $id at $sha ran no unit job to its end"
done
answer true "no earlier night tested $sha"
