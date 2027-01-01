# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The run of the pull request that made the commit proves it, and proof-run.json says which run, attempt, head, tree,
# jobs and artifacts.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  find_run
  proven_by 900
  want_says "run 900 proves $S: green, 3 named jobs green in it, 2 artifacts to take"
  jq -e --arg s "$S" --arg h "$H" --arg t "$T" '. == {source: $s, tree: $t, run: 900, attempt: 1,
    url: "https://github.com/octo/words/actions/runs/900", workflow: ".github/workflows/test.yml", event: "pull_request", head: $h,
    ci: [{path: "birdtable/ci/.github/workflows/go-lib.yml@main", sha: ("6" * 40)}], jobs: ["race (1, 2)", "race (2, 2)", "windows"],
    artifacts: [{artifact: "race-1", file: "race.json", id: 9001, digest: ("sha256:" + "c" * 64)},
      {artifact: "race-2", file: "race.json", id: 9002, digest: ("sha256:" + "c" * 64)}]}' "$state/proof-run.json" >/dev/null ||
    fail "proof-run.json: $(cat "$state/proof-run.json")"
}
break_file=go-lib/proof-join-run.sh
break_from='event: $run.event, head: $run.head_sha,'
break_to='event: $run.event, head: $source,'
