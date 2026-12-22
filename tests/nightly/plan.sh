# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly's plan over a moved main: deps always, fuzz on Linux for fuzztime, and cache-write
# entries for each test job a pull request runs (unit on Linux, an os-leg on each other runner but
# Intel macOS, race), each under that job's scope. fuzztime: off plans no fuzz. go-lib.yml's plan
# (no NIGHTLY) names neither fuzz nor cache-write, since its gate would want them. The nightly's run
# object names its own jobs alone: its gate reads every key as one of its needs.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest","macos-15-intel","ubuntu-24.04-arm"]' FUZZTIME=2m DEPS=false
  want_exit 0
  want_jq run '.deps and .fuzz and .["cache-write"] and .unit and .race' 'deps, fuzz, cache-write, unit and race on'
  want_jq run 'keys == ["cache-write", "cache-write-macos", "deps", "deps-leg", "deps-leg-macos", "extra-check", "extra-check-macos", "fuzz", "live", "os-leg", "os-leg-macos", "parts", "race", "race-macos", "unit"]' \
    "the nightly's own jobs alone, each among its gate's needs"
  want_jq fuzz '. == [{runner: "ubuntu-latest", domain: "fuzz", minutes: 60, fuzztime: "2m"}]' 'one fuzz job on Linux'
  want_jq cache '[.[] | "\(.runner) \(.scope) \(.race)"] == ["ubuntu-latest unit false", "windows-latest os-leg false", "ubuntu-24.04-arm os-leg false", "ubuntu-latest race true"]' \
    'unit, an os-leg per runner but Intel macOS, and race'
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=off
  want_jq run '.fuzz == false' 'no fuzz with fuzztime: off'
  run go-lib/plan.sh TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' 'OS=["ubuntu-latest"]' FUZZTIME=1m
  want_jq run 'has("fuzz") or has("cache-write") | not' "go-lib.yml's plan without fuzz or cache-write"
}
break_file=go-lib/plan.sh
break_from='      { [ "$r" = "$linux" ] || is_intel_macos "$r"; } && continue'
break_to='      [ "$r" = "$linux" ] && continue'
