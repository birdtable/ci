# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# CI_JOB_DEADLINE is two minutes short of the step's minutes from the step's own start: the time the job spent
# on its set-up, which JOB_START tells, does not move it. The clock is a stub that stands still.
check() {
  local real
  real=$(command -v date)
  stub_cmd date "[ \"\$*\" = +%s ] && { echo 1800000000; exit 0; }
exec $real \"\$@\""
  stub_cmd task 'echo "deadline=$CI_JOB_DEADLINE" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=shards JOB=extra-check MINUTES=10 JOB_START=1799999700 "CALLS=$work/calls"
  want_exit 0
  grep -qx 'deadline=2027-01-15T08:08:00Z' "$work/calls" || fail "the deadline: want 8 minutes from the step's start, got '$(cat "$work/calls")'"
}
break_file=go-lib/extra-check.sh
break_from='$(($(date +%s) + MINUTES'
break_to='$((${JOB_START:-$(date +%s)} + MINUTES'
