#!/usr/bin/env bash
# release-nightly: go-release.yml's read of the caller's nightly vulnerability scan, for the tag, when
# nightly-vuln names the caller's go-nightly caller. A job's output cannot be read from another run, so
# this reads what GitHub keeps of the run. Its page: docs/go-release.md, "nightly-vuln".
#
# The run read is the newest completed run of NIGHTLY on main that a schedule or a dispatch started,
# never a pull request's: one query for each event, and the newer by created_at. It must have begun
# within two days of NOW. go-nightly has no commit input, so a run on main reads its head_sha. Every
# file govulncheck reads, each go.mod, go.sum, go.work and go.work.sum and each .go file but a test's,
# of that commit's tree must be the tag's, path and blob: govulncheck ./... reports a vulnerable
# symbol only where the code reaches it, so its result is the module graph's and the code's. Then
# the run's job "nightly / deps", go-nightly's deps job (govulncheck) as the caller's job nightly
# calls it, must have succeeded.
#
# In (environment): GH_TOKEN (actions: read and contents: read), REPO (owner/name), SHA (the tag's
# commit), NIGHTLY (the workflow's file name), NOW (epoch seconds; the clock when unset).
# Out: a line in the job summary. Red, with one ::error line, on any doubt: the tag fails closed.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() {
  summary "- nightly-vuln: red: $*"
  red "go-release: nightly-vuln: refused: $*"
}

: "${REPO:?}" "${SHA:?}" "${NIGHTLY:?}"
[[ $NIGHTLY =~ ^[A-Za-z0-9._-]+\.ya?ml$ ]] || refuse "nightly-vuln '$NIGHTLY' is not a workflow file's name, such as long-runs.yml"
now=${NOW:-$(date -u +%s)}

cands=''
for ev in schedule workflow_dispatch; do
  one=$(gh api "repos/$REPO/actions/workflows/$NIGHTLY/runs?event=$ev&branch=main&status=completed&per_page=1" \
    --jq '.workflow_runs[] | "\(.id) \(.created_at) \(.event)"' 2>&1) ||
    refuse "asking GitHub for the $ev runs of $NIGHTLY on main: $one"
  [ -z "$one" ] || cands+="$one"$'\n'
done
last=$(printf '%s' "$cands" | sort -k2 | tail -n 1)
[ -n "$last" ] || refuse "no scheduled or dispatched run of $NIGHTLY on main has completed, so no scan was read"
read -r id at ev <<<"$last"
began=$(jq -n -r --arg at "$at" '$at | fromdateiso8601') || refuse "run $id of $NIGHTLY began at '$at', which is not a time"
[ $((now - began)) -le 172800 ] ||
  refuse "the last run of $NIGHTLY on main, run $id ($ev), began $at, more than two days ago"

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

# A night holds a job for each part, leg and fuzz target, more than a page: the jobs are paged through, 30
# a page, since GitHub answers 502 to 100 of a large run. gh fails when any page does, whatever it had
# printed, so a page that fails is red. Each page prints "page <GitHub's count of the jobs> <how many it
# holds>", so a page that could not be read is red too, and never "no such job".
listed=$(gh api "repos/$REPO/actions/runs/$id/jobs?filter=latest&per_page=30" --paginate \
  --jq '"page \(.total_count) \(.jobs | length)", (.jobs[] | select(.name == "nightly / deps") | "deps \(.conclusion)")' 2>&1) ||
  refuse "reading the jobs of run $id of $NIGHTLY: $listed"
whole=$(awk '$1 == "page" { if (pages++ && $2 != total) moved = 1; total = $2; read += $3 }
  END { print (pages && !moved && total ~ /^[0-9]+$/ && read == total) ? "yes" : "no" }' <<<"$listed")
[ "$whole" = yes ] || refuse "the jobs of run $id of $NIGHTLY could not all be read: GitHub's pages do not hold the number of jobs it counts"
vuln=$(awk '$1 == "deps" { print $2 }' <<<"$listed" | paste -sd, -)
case "$vuln" in
  success) ;;
  '') refuse "run $id ($ev) of $NIGHTLY has no job named nightly / deps: the caller's job that calls go-nightly is named nightly" ;;
  *) refuse "the nightly / deps job of run $id ($ev) of $NIGHTLY ended $vuln" ;;
esac
echo "go-release: nightly-vuln: run $id ($ev) of $NIGHTLY, $at, at $night: nightly / deps passed, and its scanned files are the tag's"
summary "- nightly-vuln: passed in run $id ($ev) of $NIGHTLY, $at, at $night, whose scanned files, module files and Go files, are the tag's"
exit 0
