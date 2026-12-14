# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The runner input moves the unit, race and static jobs to its label, and ubuntu-latest in os is that Linux
# runner, so no os leg or race job runs Linux a second time; race all adds only the other systems.
check() {
  local in=(TEST=true STATIC=true 'DOMAINS=["app"]' 'RACE_PARTS=["app"]' 'OS=["ubuntu-latest","windows-latest"]' RUNNER=linux-8core-arm64)
  run go-lib/plan.sh "${in[@]}"
  want_exit 0
  want_jq unit 'map(.runner) == ["linux-8core-arm64"]' 'the unit job on the runner input'
  want_jq legs 'map(.runner) == ["windows-latest"]' 'no os leg on ubuntu-latest'
  want_jq race 'map(.runner) == ["linux-8core-arm64"]' 'race on the runner input'
  want_jq static 'map(.runner) == ["linux-8core-arm64"]' 'static on the runner input'
  run go-lib/plan.sh "${in[@]}" 'CHECKS_OS=["ubuntu-latest","windows-latest"]' 'EXTRA_CHECKS=[{"task":"x","systems":["ubuntu-latest","windows-latest"]}]'
  want_jq static 'map(.runner) == ["linux-8core-arm64","windows-latest"]' 'ubuntu-latest in checks-os is the runner input'
  want_jq extra 'map(.runner) == ["linux-8core-arm64","windows-latest"]' 'ubuntu-latest in systems is the runner input'
  run go-lib/plan.sh "${in[@]}" RACE=all
  want_jq race 'map(.runner) == ["linux-8core-arm64","windows-latest"]' 'race all: no second Linux runner'
  run go-lib/plan.sh "${in[@]/RUNNER=linux-8core-arm64/RUNNER=ubuntu-latest}"
  want_jq unit 'map(.runner) == ["ubuntu-latest"]' 'unset or ubuntu-latest, as before'
  want_jq legs 'map(.runner) == ["windows-latest"]' 'as before'
}
break_file=go-lib/plan.sh
break_from='    { [ "$r" = "$linux" ] || [ "$r" = ubuntu-latest ]; } && continue'
break_to='    [ "$r" = "$linux" ] && continue'
