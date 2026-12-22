# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A pattern's hunt is planned as it was before the task setting came: every output and both lines of the
# log, word for word, as the script of that time wrote them.
check() {
  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' COUNT=100 'SYSTEMS=["ubuntu-latest", "windows-11-arm", "macos-latest"]' RACE=true PACKAGES=./a TASK= 'MODULES=["."]'
  want_exit 0
  local u w m
  u='{"runner":"ubuntu-latest","shard":1,"minutes":10,"timeout":"420s","label":"420s × 1 on ubuntu-latest, 100 times","race":true}'
  w='{"runner":"windows-11-arm","shard":1,"minutes":10,"timeout":"420s","label":"420s × 1 on windows-11-arm, 100 times","race":false}'
  m='{"runner":"macos-latest","shard":1,"minutes":10,"timeout":"420s","label":"420s × 1 on macos-latest, 100 times","race":true}'
  want_out run '{"hunt":true,"hunt-macos":true}'
  want_out hunt "[$u,$w,$m]"
  want_out hunt-by-os "{\"macos\":[$m],\"other\":[$u,$w]}"
  want_out max-parallel 2
  want_out tests '^TestFlaky$'
  want_says 'go-flake-hunt: race is off on windows-11-arm: the race detector has no windows/arm64 port'
  want_says 'go-flake-hunt: ^TestFlaky$, 100 times in each of 3 jobs (packages: ./a), from test'
}
# The label loses its count for a pattern too.
break_file=go-lib/flake-hunt.sh
break_from='times=", $count times"'
break_to='times='
