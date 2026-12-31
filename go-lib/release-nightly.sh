#!/usr/bin/env bash
# release-nightly: go-release.yml's read of the caller's nightly vulnerability scan, for the tag, when
# nightly-vuln names the caller's go-nightly caller. A job's output cannot be read from another run, so
# this reads what GitHub keeps of the run. Its page: docs/go-release.md, "nightly-vuln".
#
# The run read is the newest run of NIGHTLY on main that a schedule or a dispatch started, never a pull
# request's, whose job "nightly / deps" (go-nightly's deps job, govulncheck, as the caller's job nightly
# calls it) has ended, whether or not the run has: the scan is that job's alone. One query for each
# event, ordered by created_at, the newest first. A run still going whose job has not ended, or is not
# there yet, is passed over; a completed run without the job is red, and so is an ended job that did
# not succeed, with no older run read in its place. The run must have begun within two days of NOW.
# go-nightly has no commit input, so a run on main reads its head_sha. Every file govulncheck reads,
# each go.mod, go.sum, go.work and go.work.sum and each .go file but a test's, of that commit's tree must
# be the tag's, path and blob: govulncheck ./... reports a vulnerable symbol only where the code
# reaches it, so its result is the module graph's and the code's.
#
# In (environment): GH_TOKEN (actions: read and contents: read), REPO (owner/name), SHA (the tag's
# commit), NIGHTLY (the workflow's file name), NOW (epoch seconds; the clock when unset).
# Out: a line in the job summary. Red, with one ::error line, on any doubt: the tag fails closed.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/release-nights.sh
. "$(dirname "${BASH_SOURCE[0]}")/release-nights.sh"

refuse() {
  summary "- nightly-vuln: red: $*"
  red "go-release: nightly-vuln: refused: $*"
}

: "${REPO:?}" "${SHA:?}" "${NIGHTLY:?}"
[[ $NIGHTLY =~ ^[A-Za-z0-9._-]+\.ya?ml$ ]] || refuse "nightly-vuln '$NIGHTLY' is not a workflow file's name, such as long-runs.yml"

# The newest PAGE runs of each event. A full page hides older runs, so no run older than a full page's
# oldest is read: the hidden ones may be newer.
PAGE=10
cands='' floor=''
for ev in schedule workflow_dispatch; do
  one=$(gh api "repos/$REPO/actions/workflows/$NIGHTLY/runs?event=$ev&branch=main&per_page=$PAGE" \
    --jq '.workflow_runs[] | "\(.id) \(.created_at) \(.event) \(.status)"' 2>&1) ||
    refuse "asking GitHub for the $ev runs of $NIGHTLY on main: $one"
  [ -n "$one" ] || continue
  cands+="$one"$'\n'
  if [ "$(grep -c . <<<"$one")" -ge "$PAGE" ]; then
    oldest=$(awk '{ print $2 }' <<<"$one" | sort | head -n 1)
    [[ $oldest < $floor ]] || floor=$oldest
  fi
done

# A night holds a job for each part, leg and fuzz target, more than a page: the jobs are paged through, 30
# a page, since GitHub answers 502 to 100 of a large run. gh fails when any page does, whatever it had
# printed, so a page that fails is red. Each page prints "page <GitHub's count of the jobs> <how many it
# holds>", so a page that could not be read is red too, and never "no such job".
read_deps() { # $1 a run id; sets listed
  listed=$(gh api "repos/$REPO/actions/runs/$1/jobs?filter=latest&per_page=30" --paginate \
    --jq '"page \(.total_count) \(.jobs | length)", (.jobs[] | select(.name == "nightly / deps") | "deps \(.status) \(.conclusion)")' 2>&1) ||
    refuse "reading the jobs of run $1 of $NIGHTLY: $listed"
  whole=$(awk '$1 == "page" { if (pages++ && $2 != total) moved = 1; total = $2; read += $3 }
    END { print (pages && !moved && total ~ /^[0-9]+$/ && read == total) ? "yes" : "no" }' <<<"$listed")
  [ "$whole" = yes ] || refuse "the jobs of run $1 of $NIGHTLY could not all be read: GitHub's pages do not hold the number of jobs it counts"
}

found=''
while read -r id at ev status; do
  [ -n "$id" ] || continue
  [[ -z $floor || ! $at < $floor ]] || break
  night_age "$at" || refuse "run $id of $NIGHTLY began at '$at', which is not a time"
  # shellcheck disable=SC2154 # night_age sets age
  [ "$age" -le "$night_max" ] ||
    refuse "the newest run of $NIGHTLY on main left to read, run $id ($ev), began $at, more than two days ago"
  read_deps "$id"
  jobs=$(awk '$1 == "deps"' <<<"$listed")
  if [ "$status" != completed ]; then
    [ -n "$jobs" ] || continue
    awk '$2 != "completed" { going = 1 } END { exit !going }' <<<"$jobs" && continue
  fi
  found=yes
  break
done <<<"$(sort -r -k2 <<<"$cands")"
[ -n "$found" ] || refuse "no scheduled or dispatched run of $NIGHTLY on main that could be read has a nightly / deps job that ended, so no scan was read"

night=$(gh api "repos/$REPO/actions/runs/$id" --jq .head_sha 2>&1) || refuse "reading run $id of $NIGHTLY: $night"
[[ $night =~ ^[0-9a-f]{40}$ ]] || refuse "run $id of $NIGHTLY names no commit: '$night'"

# Each tree's scanned files, module files and Go files but tests, "<path> <blob>" a line, sorted.
# A truncated tree is red, since a file left out could differ.
modq='if .truncated then "truncated" else (.tree[] | select(.type == "blob" and (.path | (test("(^|/)go\\.(mod|sum|work|work\\.sum)$") or (test("\\.go$") and (test("_test\\.go$") | not))))) | "\(.path) \(.sha)") end'
mine='' theirs=''
for side in mine:"$SHA" theirs:"$night"; do
  ref=${side#*:}
  out=$(gh api "repos/$REPO/git/trees/$ref?recursive=1" --jq "$modq" 2>&1) || refuse "reading the tree of $ref: $out"
  [ "$out" != truncated ] || refuse "GitHub truncated the tree of $ref, so its scanned files cannot all be read"
  printf -v "${side%%:*}" '%s' "$(sort <<<"$out")"
done
grep -Eq '(^|/)go\.mod ' <<<"$mine" || refuse "the tag's commit $SHA holds no go.mod"
if [ "$mine" != "$theirs" ]; then
  diffs=$(diff <(echo "$theirs") <(echo "$mine") | sed -n 's/^[<>] \([^ ]*\) .*/\1/p' | sort -u | paste -sd, -)
  refuse "run $id of $NIGHTLY read $night, whose scanned files are not the tag's ($diffs), so its scan says nothing of the tag's code"
fi

vuln=$(awk '$1 == "deps" { print $3 }' <<<"$listed" | paste -sd, -)
case "$vuln" in
  success) ;;
  '') refuse "run $id ($ev) of $NIGHTLY has no job named nightly / deps: the caller's job that calls go-nightly is named nightly" ;;
  *) refuse "the nightly / deps job of run $id ($ev) of $NIGHTLY ended $vuln" ;;
esac
echo "go-release: nightly-vuln: run $id ($ev) of $NIGHTLY, $at, at $night: nightly / deps passed, and its scanned files are the tag's"
summary "- nightly-vuln: passed in run $id ($ev) of $NIGHTLY, $at, at $night, whose scanned files, module files and Go files, are the tag's"
exit 0
