# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The plan: shards jobs on each system, each with the job's minutes and a test timeout 3 minutes
# short of them; race off on windows-11-arm, which has no race detector; and a setting outside the
# standard refused: a runner it does not use, a job over 10 minutes, too many jobs, a path outside.
check() {
  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' COUNT=50 SHARDS=2 'SYSTEMS=["ubuntu-latest", "windows-11-arm"]' RACE=true MINUTES=8
  want_exit 0
  want_jq run '.hunt == true' 'a hunt'
  want_out tests '^TestFlaky$'
  want_jq hunt 'length == 4 and all(.[]; .minutes == 8 and .timeout == "300s")' 'four jobs of 8 minutes, each go test -timeout 300s'
  want_jq hunt '[.[] | select(.runner == "ubuntu-latest") | .shard] == [1, 2]' 'shards 1 and 2 on ubuntu-latest'
  want_jq hunt 'all(.[]; .race == (.runner != "windows-11-arm"))' 'race on, but off on windows-11-arm'
  want_says 'go-flake-hunt: race is off on windows-11-arm'

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' SHARDS=5 'SYSTEMS=["ubuntu-latest", "macos-latest"]' MACOS_MAX_PARALLEL=3
  want_exit 0
  want_out max-parallel 3
  want_jq hunt-by-os '(.macos | length) == 5 and (.other | length) == 5 and all(.macos[]; .runner == "macos-latest")' "the macOS shards apart from the others"
  want_jq run '.hunt and .["hunt-macos"]' "both halves on"

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' 'SYSTEMS=["ubuntu-latest"]'
  want_exit 0
  want_out max-parallel 2
  want_jq run '.hunt and (.["hunt-macos"] | not)' "no macOS job without a macOS system"

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' 'SYSTEMS=["macos-latest"]' MACOS_MAX_PARALLEL=0
  want_exit 1
  want_says "go-flake-hunt: refused: macos-max-parallel is '0', which is not a whole number of 1 or more"

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' 'SYSTEMS=["macos-13"]'
  want_exit 1
  want_says 'go-flake-hunt: refused: systems names macos-13, which is not a runner the standard uses'

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' MINUTES=30
  want_exit 1
  want_says 'go-flake-hunt: refused: minutes is not a whole number from 4 to 10: a hunt job has 10 minutes at most'

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' SHARDS=5 'SYSTEMS=["ubuntu-latest", "windows-latest", "macos-latest", "ubuntu-24.04-arm", "windows-11-arm"]'
  want_exit 1
  want_says 'go-flake-hunt: refused: systems × shards is 25 jobs; a hunt has 20 at most'

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' 'PACKAGES=./a/../../b'
  want_exit 1
  want_says 'go-flake-hunt: refused: packages names ./a/../../b'

  run go-lib/flake-hunt.sh 'TEST=^TestFlaky$' TARGET_REPOSITORY=birdtable/go-run SELF_REPOSITORY=birdtable/go-run
  want_exit 1
  want_says "go-flake-hunt: refused: target-repository is only for birdtable/ci's own canary"
}
# A system outside the standard is taken: a hunt on a runner no other job of the standard uses.
break_file=go-lib/flake-hunt.sh
break_from='    refuse "systems names $s, which is not a runner the standard uses'
break_to='    true "systems names $s, which is not a runner the standard uses'
