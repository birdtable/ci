# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly.sh lists the newest 10 runs of each event. A full page hides older runs, so nothing older
# than it is read: ten dispatches still going are red, though an older schedule passed.
# shellcheck source=tests/release/nightly-common.sh
. "$suite_dir/nightly-common.sh"
check() {
  local ten='' i
  going in_progress null
  for i in 0 1 2 3 4 5 6 7 8 9; do
    ten+="${ten:+,}$(a_run 2$i 2026-12-10T0$i:00:00Z workflow_dispatch in_progress)"
    deps 2$i ''
  done
  listing workflow_dispatch "$ten"
  red_for 'no scheduled or dispatched run of long-runs.yml on main that could be read'
}
# The older run is read past the full page.
break_file=go-lib/release-nightly.sh
break_from='[[ -z $floor || ! $at < $floor ]] ||'
break_to='[[ -n $at ]] ||'
