# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# task: the repository's own task in place of go test. It names no pattern, and still plans its jobs,
# on Windows and on macOS, with shards, minutes and packages as for a pattern. Nothing says 100 times.
check() {
  run go-lib/flake-hunt.sh TASK=hunt:list COUNT=100 'SYSTEMS=["windows-latest", "macos-latest"]' SHARDS=2 MINUTES=8 PACKAGES=./a 'MODULES=["."]' RACE=false
  want_exit 0
  want_jq run '.hunt and .["hunt-macos"]' 'both halves on'
  want_out tests ''
  want_jq hunt 'length == 4 and all(.[]; .minutes == 8 and .timeout == "300s" and .race == false)' 'four jobs of 8 minutes, race off'
  want_jq hunt-by-os '[.other[] | .runner, .shard] == ["windows-latest", 1, "windows-latest", 2]' 'two jobs on windows-latest'
  want_jq hunt-by-os '[.macos[] | .runner, .shard] == ["macos-latest", 1, "macos-latest", 2]' 'two jobs on macos-latest'
  want_jq hunt '.[0].label == "300s × 1 on windows-latest"' 'a label with no count'
  want_says 'go-flake-hunt: task hunt:list, once in each of 4 jobs (packages: ./a)'
  want_not_says 'times'
}
# A task's empty pattern reads as no test to hunt: no job runs, and the call is green.
break_file=go-lib/flake-hunt.sh
break_from='if [ -z "$tests${TASK:-}" ]; then'
break_to='if [ -z "$tests" ]; then'
