# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check on a system checks-os does not list is one job there and nothing more: the caller's static
# and gragas jobs are as they are without it. Its settings and its plan are read in turn, as changes does.
list='[{"task":"link","systems":["ubuntu-24.04-arm"]}]'
plan() { # $1 extra-checks
  run go-lib/settings.sh 'MODULES=["."]' 'CHECKS_OS=["ubuntu-latest"]' "EXTRA_CHECKS=$1"
  want_exit 0
  run go-lib/plan.sh TEST=true STATIC=true SKIP=false 'DOMAINS=["core","cli","docs"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","windows-latest"]' 'CHECKS_OS=["ubuntu-latest"]' "EXTRA_CHECKS=$1"
  want_exit 0
}
check() {
  local k before=''
  plan '[]'
  want_jq extra '. == []' 'no extra-check without an entry'
  for k in unit legs race static gragas; do before="$before$k $(got "$k")"$'\n'; done
  plan "$list"
  want_jq extra 'map("\(.task) \(.runner)") == ["link ubuntu-24.04-arm"]' 'exactly one job on the entry'"'"'s system'
  want_jq static 'map("\(.runner) \(.domain)") == ["ubuntu-latest core","ubuntu-latest cli","ubuntu-latest docs"]' 'static on checks-os alone'
  want_jq gragas '. == [{runner: "ubuntu-latest"}]' 'gragas on the first system of checks-os'
  for k in unit legs race static gragas; do
    grep -qxF -- "$k $(got "$k")" <<<"$before" || fail "$k: changed by the extra-check: '$(got "$k")'"
  done
}
# The old refusal: the systems of checks-os alone.
break_file=go-lib/settings.sh
break_from='map(select(test("^[^#]"))) + $named'
break_to='$named'
