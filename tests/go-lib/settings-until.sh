# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A hunt runs until its until date; once the date has passed, the hunt is refused, so a forgotten
# hunt stops on its own. A count, a hunt-os or an until that is not one is refused too.
check() {
  run go-lib/settings.sh RUN=TestFlaky COUNT=50 UNTIL=2026-12-08 TODAY=2026-12-09
  want_exit 1
  want_says "go-lib: refused: the hunt's until date 2026-12-08 has passed"
  run go-lib/settings.sh RUN=TestFlaky COUNT=50 UNTIL=2026-12-09 TODAY=2026-12-09
  want_exit 0
  run go-lib/settings.sh RUN=TestFlaky COUNT=0
  want_exit 1
  want_says 'count is not a whole number of 1 or more'
  run go-lib/settings.sh RUN=TestFlaky 'HUNT_OS=ubuntu latest'
  want_exit 1
  want_says 'go-lib: refused: hunt-os is not a runner label'
  run go-lib/settings.sh RUN=TestFlaky UNTIL=12/09/2026
  want_exit 1
  want_says 'go-lib: refused: until is not a date, YYYY-MM-DD'
}
break_file=go-lib/settings.sh
break_from='    [[ $today > $UNTIL ]] && refuse'
break_to='    false && refuse'
