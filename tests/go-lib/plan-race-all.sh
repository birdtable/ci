# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# race: all races each runner but Linux inside its os leg, which go-lib.yml runs under -race with it,
# so the race job stays on Linux: no system runs its race parts twice (a hosted macOS runner is one of
# a few the organization shares), and an Intel macOS runner, whose legs are report-only, gets no race
# job for gate to read.
check() {
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel","app"]' 'RACE_PARTS=["kernel"]' \
    'OS=["ubuntu-latest","windows-latest","macos-latest","macos-13"]' RACE=all
  want_exit 0
  want_jq race 'map([.runner, .domain]) == [["ubuntu-latest","kernel"]]' 'race: all: the race job on Linux alone'
  want_jq legs 'map(.runner) | unique == ["macos-latest","windows-latest"]' 'race: all: the other runners as legs'
  want_jq report 'map(.runner) | unique == ["macos-13"]' 'race: all: Intel macOS report-only'
  grep -qF "RACE: \${{ inputs.race == 'all' }}" "$CI/.github/workflows/go-lib.yml" ||
    fail "go-lib.yml: no job passes RACE as inputs.race == 'all', so race: all would race nothing off Linux"
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=["kernel"]' 'OS=["ubuntu-latest","windows-latest"]' RACE=linux
  want_jq race 'map(.runner) == ["ubuntu-latest"]' 'race: linux: the race job on Linux'
}
break_file=go-lib/plan.sh
break_from='    for d in $race_parts; do race="$race$(entry "$linux" "$d")$nl"; done'
break_to='    for x in $linux $os; do for d in $race_parts; do race="$race$(entry "$x" "$d")$nl"; done; done'
