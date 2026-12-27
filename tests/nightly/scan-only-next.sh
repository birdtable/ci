# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The night after a scan-only run at the same commit is moved: that run ran deps and its legs and no
# unit job, so it did not test the commit.
sha=1c78c04cb6895e9fdc43118e234e2412891a9c5e
check() {
  mkdir -p "$stub"
  jq -n -c --arg sha "$sha" '{workflow_runs: [{id: 30, event: "workflow_dispatch", status: "completed",
    conclusion: "success", head_sha: $sha, head_branch: "main", path: ".github/workflows/nightly.yml",
    repository: {full_name: "birdtable/go-proc"}, head_repository: {full_name: "birdtable/go-proc"}}]}' >"$stub/runs.json"
  printf '%s' '{"total_count":3,"jobs":[{"id":1,"run_attempt":1,"name":"nightly / changes","conclusion":"success"},{"id":2,"run_attempt":1,"name":"nightly / deps leg darwin","conclusion":"success"},{"id":3,"run_attempt":1,"name":"nightly / deps","conclusion":"success"}]}' >"$stub/jobs.json"
  stub_cmd gh "case \"\$*\" in
*/workflows/nightly.yml/runs\?head_sha=$sha*) cat '$stub/runs.json' ;;
*/runs/30/*jobs*) cat '$stub/jobs.json' ;;
*) echo 'gh: Not Found (HTTP 404)' >&2; exit 1 ;;
esac"
  run go-lib/moved.sh EVENT=schedule SCAN_ONLY= REPO=birdtable/go-proc SHA=$sha RUN_ID=99 \
    WORKFLOW_REF=birdtable/go-proc/.github/workflows/nightly.yml@refs/heads/main
  want_exit 0
  want_out moved true
  want_says 'moved: run 30 at 1c78c04cb6895e9fdc43118e234e2412891a9c5e ran no unit job to its end'
}
break_file=go-lib/moved.sh
break_from='test("(^| / )unit ")'
break_to='test("deps")'
