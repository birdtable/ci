#!/usr/bin/env bash
# report: the nightly's report, run as a step of the caller's own report job with the caller's token
# (issues: write and actions: write). A red night adds a comment to the repository's one standing
# issue, opening or reopening it; a green night closes it. A green night over an unmoved main ran
# the vulnerability scan alone, so it proves nothing of the tree and writes nothing on the issue.
# The keeper enables the nightly's workflow again when main's last commit is KEEP_DAYS old, before
# GitHub switches a schedule off after 60 days without activity. Its page: docs/nightly-report.md.
#
# In (environment): MODE (issue, summary or off), RESULT (success, failure, cancelled or skipped:
# the nightly call's result), MOVED (the nightly's moved output: true, false, or empty when the call
# did not get that far; needed when RESULT is success), VULN (the nightly's vuln output, or empty),
# UNUSED_SKIPS (the nightly's unused-skips output, a JSON list of {package, test, system}, or empty),
# RUN_URL, SHA, REPO, KEEPER (true or false), WORKFLOW (the nightly's file name; from WORKFLOW_REF,
# github.workflow_ref, when empty), KEEP_DAYS (45), GH_TOKEN, and NOW (epoch seconds, for the
# fixtures; the clock when unset). Out: issue=<number or empty> to $GITHUB_OUTPUT, one summary line,
# an error line and exit 1 when GitHub refuses a call.
set -uo pipefail
marker='<!-- birdtable-ci nightly-report -->'
stop() {
  echo "::error title=nightly-report::nightly-report: $*"
  exit 1
}
out() { printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/stdout}"; }
summary() { printf '%s\n' "$*" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"; }

mode=${MODE:-issue}
case $mode in issue | summary | off) ;; *) stop "refused: mode is not one of issue summary off" ;; esac
case ${KEEPER:-true} in true | false) ;; *) stop "refused: keeper is not true or false" ;; esac
case ${RESULT:-} in
success) night=green ;;
failure | cancelled) night=red ;;
skipped) night=skipped ;;
*) stop "refused: result is '${RESULT:-}', not one of success failure cancelled skipped" ;;
esac
[[ ${KEEP_DAYS:-45} =~ ^[1-9][0-9]?$ ]] && [ "${KEEP_DAYS:-45}" -lt 60 ] ||
  stop "refused: keep-days is not a whole number of days under 60"
[[ ${SHA:-} =~ ^[0-9a-f]{40}$ ]] || stop "refused: sha is '${SHA:-}', not a 40-hex commit"
case ${MOVED:-} in
true | false) ;;
'') [ "$night" != green ] || stop "refused: moved is empty on a green night: pass the nightly's moved output" ;;
*) stop "refused: moved is '${MOVED:-}', not true or false" ;;
esac
# A green night over an unmoved main ran deps alone: it says nothing of the tree a red night named.
[ "$night" != green ] || [ "${MOVED:-}" = true ] || night=unmoved

note="the night of $SHA is $night"
[ "$night" != unmoved ] || note="main has not moved from $SHA; the vulnerability scan alone ran, green"
[ "${VULN:-}" != failure ] || note="$note; the vulnerability scan is red"
echo "nightly-report: $note: ${RUN_URL:-}"
# Each listed skip the full night never saw, by name. A name is printed in code marks and printable
# ASCII alone, so a test's name cannot mention anyone or write a command.
unused=$(jq -r 'def shown: gsub("[^ -~]|`"; "?");
  .[] | "listed skip did not happen: `\(.package | shown) \(.test | shown)` on \(.system | shown); take it out of allowed-skips"' \
  <<<"${UNUSED_SKIPS:-[]}" 2>/dev/null) || stop "refused: unused-skips is not the nightly's unused-skips output"
if [ -n "$unused" ]; then
  while IFS= read -r l; do
    echo "::warning title=nightly-report::$l"
    summary "nightly-report: $l"
  done <<<"$unused"
fi
more=$'\n\n'$unused
issue=
if [ "$mode" = issue ] && { [ "$night" = red ] || [ "$night" = green ]; }; then
  found=$(gh api --paginate "repos/$REPO/issues?state=all&creator=github-actions%5Bbot%5D&per_page=100" \
    --jq ".[] | select(.pull_request == null and ((.body // \"\") | contains(\"$marker\"))) | \"\(.number) \(.state)\"" 2>&1) ||
    stop "GitHub did not list the repository's issues: $found"
  read -r issue state <<<"$(sort -n <<<"$found" | head -n 1)"
  if [ "$night" = red ]; then
    if [ -z "$issue" ]; then
      body="$marker
The nightly's standing report for this repository: each red night adds a comment, a green night
closes this issue, and the next red night opens it again."
      issue=$(gh api -X POST "repos/$REPO/issues" -f title="nightly: red" -f body="$body" --jq .number 2>&1) ||
        stop "GitHub did not open the standing issue: $issue"
      echo "nightly-report: opened the standing issue #$issue"
    elif [ "$state" = closed ]; then
      err=$(gh api -X PATCH "repos/$REPO/issues/$issue" -f state=open 2>&1 >/dev/null) ||
        stop "GitHub did not reopen issue #$issue: $err"
      echo "nightly-report: reopened the standing issue #$issue"
    fi
    err=$(gh api -X POST "repos/$REPO/issues/$issue/comments" -f body="Red: $note. ${RUN_URL:-}${unused:+$more}" 2>&1 >/dev/null) ||
      stop "GitHub did not comment on issue #$issue: $err"
  elif [ -n "$issue" ] && [ "$state" = open ]; then
    err=$(gh api -X POST "repos/$REPO/issues/$issue/comments" -f body="Green: $note. ${RUN_URL:-}${unused:+$more}" 2>&1 >/dev/null) ||
      stop "GitHub did not comment on issue #$issue: $err"
    err=$(gh api -X PATCH "repos/$REPO/issues/$issue" -f state=closed -f state_reason=completed 2>&1 >/dev/null) ||
      stop "GitHub did not close issue #$issue: $err"
    echo "nightly-report: closed the standing issue #$issue"
  fi
fi
out issue "$issue"
[ "$mode" = off ] || summary "nightly-report: $note: ${RUN_URL:-}${issue:+ (issue #$issue)}"

[ "${KEEPER:-true}" = true ] || exit 0
workflow=${WORKFLOW:-}
if [ -z "$workflow" ]; then
  workflow=${WORKFLOW_REF:-}
  workflow=${workflow%%@*}
  workflow=${workflow##*/}
fi
[[ $workflow =~ ^[A-Za-z0-9_.-]+\.ya?ml$ ]] || stop "refused: the nightly's workflow file is '$workflow', not a file name"
at=$(gh api "repos/$REPO/commits/main" --jq '.commit.committer.date | fromdateiso8601' 2>&1) ||
  stop "GitHub did not name main's last commit: $at"
[[ $at =~ ^[0-9]+$ ]] || stop "GitHub's date for main's last commit is not a date: $at"
days=$(((${NOW:-$(date +%s)} - at) / 86400))
if [ "$days" -lt "${KEEP_DAYS:-45}" ]; then
  echo "nightly-report: keeper: main's last commit is $days days old, under ${KEEP_DAYS:-45}"
  exit 0
fi
err=$(gh api -X PUT "repos/$REPO/actions/workflows/$workflow/enable" 2>&1 >/dev/null) ||
  stop "GitHub did not enable $workflow again: $err"
echo "nightly-report: keeper: main's last commit is $days days old; $workflow enabled again, before GitHub's 60 days switch its schedule off"
