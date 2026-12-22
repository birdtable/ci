# shellcheck shell=bash disable=SC2154
# (Sourced by the moved-* cases, never run by itself: tests/cases.sh passes over *-common.sh.)
# One earlier night of 65 jobs, run 40, at tonight's commit: its one unit job is number 64, so on the
# third page of 30. pages writes GitHub's answers, and nightly asks moved.sh.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
pages() { # $1 the page whose request fails (none: 0), $2 the count GitHub gives of the jobs
  mkdir -p "$stub"
  jq -n -c --arg sha "$sha" '{workflow_runs: [{id: 40, event: "schedule", status: "completed",
    conclusion: "success", head_sha: $sha, head_branch: "main", path: ".github/workflows/nightly.yml",
    repository: {full_name: "birdtable/skein"}, head_repository: {full_name: "birdtable/skein"}}]}' >"$stub/runs.json"
  local p
  for p in 1 2 3; do
    jq -n -c --argjson p "$p" --argjson count "$2" '{total_count: $count, jobs: [range(1; 66)
      | select(. > ($p - 1) * 30 and . <= $p * 30)
      | {id: ., run_attempt: 1, conclusion: "success", name: (if . == 64 then "nightly / unit core" else "nightly / static \(.)" end)}]}' >"$stub/page-$p.json"
  done
  stub_cmd gh "case \"\$*\" in
*/workflows/nightly.yml/runs\?*) cat '$stub/runs.json' ;;
*'/runs/40/jobs?filter=latest&per_page=30&page='*)
  p=\${2##*page=}
  [ \"\$p\" != $1 ] || { echo 'gh: Server Error (HTTP 502)' >&2; exit 1; }
  cat '$stub/page-'\"\$p\"'.json' ;;
*) echo 'gh: Server Error (HTTP 502)' >&2; exit 1 ;;
esac"
}
nightly() {
  run go-lib/moved.sh EVENT=schedule REPO=birdtable/skein SHA=$sha RUN_ID=99 \
    WORKFLOW_REF=birdtable/skein/.github/workflows/nightly.yml@refs/heads/main
}
