# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The job's own deadline, two minutes short of timeout-minutes from the job's start: a run still going
# then is stopped, and the job fails naming the packages that started and never finished, before the
# runner would cancel the job with no reason. Here the job started 58 s ago with 3 minutes, so its
# deadline is 2 s away, and the package takes 6 s.
check() {
  stub_cmd go '
echo "{\"Action\":\"start\",\"Package\":\"example.com/m/slow\"}"
echo "{\"Action\":\"run\",\"Package\":\"example.com/m/slow\",\"Test\":\"TestSlow\"}"
sleep 6
echo "{\"Action\":\"pass\",\"Package\":\"example.com/m/slow\",\"Test\":\"TestSlow\"}"
echo "{\"Action\":\"pass\",\"Package\":\"example.com/m/slow\"}"'
  run go-lib/test.sh JOB=unit MINUTES=3 JOB_START=$(($(date +%s) - 58)) POLL=1 TIMEOUT=60s
  want_exit 1
  want_says 'unit: deadline: unit ran out of job time (3m): example.com/m/slow'
  want_summary 'unit: deadline: unit ran out of job time (3m): example.com/m/slow'
}
break_file=go-lib/test.sh
break_from='  if [ "$(date +%s)" -ge "$deadline" ]; then'
break_to='  if false; then'
