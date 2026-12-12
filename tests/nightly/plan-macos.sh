# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly's macOS cap: macos-max-parallel reaches each job whose rows may be on macOS, through the
# plan's max-parallel. The macOS rows of os-leg and race go to os-leg-macos and race-macos, the rest stay,
# and legs and race stay whole for the parts check. cache-write and extra-check take the cap only when a
# row of theirs is on macOS, else 256. Unset, the cap is 2; 0 is refused.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core","cli"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest","macos-latest","macos-15-intel"]' RACE=all FUZZTIME=off MACOS_MAX_PARALLEL=3
  want_exit 0
  want_jq max-parallel '. == {"os-leg-macos": 3, "race-macos": 3, "os-report": 3, "cache-write": 3, "extra-check": 256}' \
    'the cap of 3 on each job with macOS rows, and 256 on extra-check, which has none'
  want_jq legs-by-os '([.macos[].runner] | unique) == ["macos-latest"] and (.macos | length) == 2' "os-leg's macOS rows, one a domain"
  want_jq legs-by-os '([.other[].runner] | unique) == ["windows-latest"]' 'the other legs, as before'
  want_jq legs 'length == 4' 'legs whole, for the parts check'
  want_jq race-by-os '([.macos[].runner] | unique) == ["macos-15-intel", "macos-latest"]' "race's macOS rows"
  want_jq race-by-os '([.other[].runner] | unique) == ["ubuntu-latest", "windows-latest"]' "race's other rows"
  want_jq run '.["os-leg"] and .["os-leg-macos"] and .race and .["race-macos"]' 'both halves of os-leg and race on'

  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest"]' FUZZTIME=off
  want_exit 0
  want_jq max-parallel '.["os-leg-macos"] == 2 and .["cache-write"] == 256' 'the cap of 2 when unset, and 256 on a cache-write with no macOS row'
  want_jq run '.["os-leg"] and (.["os-leg-macos"] | not) and (.["race-macos"] | not)' 'no macOS job without a macOS runner'

  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","macos-latest"]' FUZZTIME=off MACOS_MAX_PARALLEL=0
  want_exit 1
  want_says "go-nightly: macos-max-parallel is '0', which is not a whole number of 1 or more"
}
break_file=go-lib/plan.sh
break_from='"os-report": $cap'
break_to='"os-report": 256'
