# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly's macOS chain: the plan splits the rows of os-leg, race, extra-check and cache-write into
# macos and other (legs-by-os, race-by-os, extra-by-os, cache-by-os), runs each half only when it has
# rows, keeps legs and race whole for the parts check, and gives max-parallel, the chain's cap, from
# macos-max-parallel: 2 when unset, 0 refused.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core","cli"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest","macos-latest","macos-15-intel"]' RACE=all FUZZTIME=off MACOS_MAX_PARALLEL=3 \
    'EXTRA_CHECKS=[{"task":"cross","systems":["windows-latest","macos-latest"]}]'
  want_exit 0
  want_out max-parallel 3
  want_jq legs-by-os '([.macos[].runner] | unique) == ["macos-latest"] and (.macos | length) == 2' "os-leg's macOS rows, one a domain"
  want_jq legs-by-os '([.other[].runner] | unique) == ["windows-latest"]' 'the other legs, as before'
  want_jq legs 'length == 4' 'legs whole, for the parts check'
  want_jq race-by-os '([.macos[].runner] | unique) == ["macos-15-intel", "macos-latest"]' "race's macOS rows"
  want_jq race-by-os '([.other[].runner] | unique) == ["ubuntu-latest", "windows-latest"]' "race's other rows"
  want_jq extra-by-os '[.macos[] | "\(.task) \(.runner)"] == ["cross macos-latest"] and [.other[] | "\(.task) \(.runner)"] == ["cross windows-latest"]' \
    "extra-check's rows by system"
  want_jq cache-by-os '(.macos | length) > 0 and all(.macos[]; .runner | test("^macos-")) and all(.other[]; .runner | test("^macos-") | not)' \
    "cache-write's rows by system"
  want_jq run '[.["os-leg", "os-leg-macos", "race", "race-macos", "extra-check", "extra-check-macos", "cache-write", "cache-write-macos"]] | all' \
    'both halves of each split job on'

  # xcode-27 is a macOS runner whose label does not say so: an extra-check there is under the cap too.
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' FUZZTIME=off 'EXTRA_CHECKS=[{"task":"cross","systems":["xcode-27","ubuntu-24.04-arm"]}]'
  want_exit 0
  want_jq extra-by-os '[.macos[].runner] == ["xcode-27"] and [.other[].runner] == ["ubuntu-24.04-arm"]' 'xcode-27 in the macOS chain'

  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest"]' FUZZTIME=off
  want_exit 0
  want_out max-parallel 2
  want_jq run '.["os-leg"] and .["cache-write"] and ([.["os-leg-macos", "race-macos", "extra-check-macos", "cache-write-macos"]] | any | not)' \
    'no macOS job without a macOS runner'

  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","macos-latest"]' FUZZTIME=off MACOS_MAX_PARALLEL=0
  want_exit 1
  want_says "go-nightly: macos-max-parallel is '0', which is not a whole number of 1 or more"
}
break_file=go-lib/plan.sh
break_from='macos: [.[] | select(.runner | test("^(macos|xcode)-"))]'
break_to='macos: [.[] | select(.runner | test("^macos-"))]'
