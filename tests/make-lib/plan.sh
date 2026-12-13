# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# make-lib's plan: every row runs on a change to code, a row's paths run it on a change to them alone,
# and the rows split by system, the macOS ones capped at macos-max-parallel (2 when unset). A job with
# no row is in skipped, which gate's verdict reads.
targets='[{"target":"tsan","runner":"macos-26"},{"target":["test","lint"],"runner":"macos-15"},{"target":"docs","paths":["README.md"]}]'
check() {
  run make-lib/plan.sh SKIP=false "TARGETS=$targets" MACOS_MAX_PARALLEL=1
  want_exit 0
  want_out max-parallel 1
  want_out target true
  want_out target-macos true
  want_out skipped '[]'
  want_jq targets-by-os '[.macos[] | "\(.name) \(.runner) \(.minutes)"] == ["make tsan macos-26 10", "make test lint macos-15 10"]' "the macOS rows, in order"
  want_jq targets-by-os '.other == [{"name":"make docs","target":"docs","runner":"ubuntu-latest","minutes":10}]' "the other row"

  # Only README.md changed: the docs row alone, by its paths.
  run make-lib/plan.sh SKIP=true 'CHECKS={"target:3":true}' "TARGETS=$targets"
  want_exit 0
  want_out max-parallel 2
  want_out target true
  want_out target-macos false
  want_out skipped '["target-macos"]'

  run make-lib/plan.sh SKIP=true 'CHECKS={}' "TARGETS=$targets"
  want_exit 0
  want_out skipped '["target","target-macos"]'
  want_says 'no target row runs'

  run make-lib/plan.sh SKIP=maybe "TARGETS=$targets"
  want_exit 1
  want_says "changes gave skip 'maybe'"

  run make-lib/plan.sh SKIP=false "TARGETS=$targets" MACOS_MAX_PARALLEL=0
  want_exit 1
  want_says "macos-max-parallel is '0'"
}
break_file=make-lib/plan.sh
break_from='{macos: [.[] | select(.macos) | del(.macos)]'
break_to='{macos: []'
