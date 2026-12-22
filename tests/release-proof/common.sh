# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# One night at the tag's tree, whose jobs are over two pages: 30 unit jobs, then macos-latest's one job.
# Sourced by the os-proof-page* cases. $stub/page-<n>.json is a page; with no such file GitHub answers 502.
tree=4b825dc642cb6eb9a060e54bf8d69288fbee4904
night() { # $1 the conclusion of the job on page 2
  mkdir -p "$stub"
  jq -n -c --arg tree "$tree" '{workflow_runs: [{id: 40, event: "schedule", status: "completed", conclusion: "success",
    head_branch: "main", path: ".github/workflows/nightly.yml", created_at: "2026-12-08T03:00:00Z",
    html_url: "https://github.com/birdtable/go-proc/actions/runs/40", head_commit: {tree_id: $tree},
    repository: {full_name: "birdtable/go-proc"}, head_repository: {full_name: "birdtable/go-proc"}}]}' >"$stub/runs.json"
  jq -n -c '{total_count: 31, jobs: [range(1; 31) | {id: ., name: "nightly / unit d\(.)", conclusion: "success", run_attempt: 1}]}' >"$stub/page-1.json"
  jq -n -c --arg c "$1" '{total_count: 31, jobs: [{id: 31, name: "nightly / os-leg macos-latest core", conclusion: $c, run_attempt: 1}]}' >"$stub/page-2.json"
  stub_cmd gh "case \"\$*\" in
*/workflows/nightly.yml/runs\?branch=main*) cat '$stub/runs.json' ;;
*/runs/40/jobs\?filter=latest\&per_page=30\&page=*) cat '$stub/page-'\"\${2##*page=}\".json 2>/dev/null || { echo 'gh: Server Error (HTTP 502)' >&2; exit 1; } ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
}
proof() { # $1 os-proof
  run go-lib/os-proof.sh "OS_PROOF=$1" REPO=birdtable/go-proc TREE=$tree \
    'PATHS=[".github/workflows/nightly.yml"]' 'OS=["ubuntu-latest","macos-latest"]'
}
