# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A list of jobs that is not the whole of one attempt is red, and one GitHub does not give too. A re-run of the failed jobs
# alone is whole: GitHub lists each job at the new attempt.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  edit "$(jobs_of 900)" '.total_count = 5'
  find_run
  refused "run 900's jobs are not read whole: GitHub counts 5 jobs of it, and lists 4"
  new_world
  edit "$(jobs_of 900)" '.jobs[0].run_attempt = 2'
  find_run
  refused "run 900's jobs are not read whole: its jobs are of 2 attempts"
  new_world
  down "$(jobs_of 900)"
  find_run
  refused "could not ask GitHub for run 900's jobs, page 1, which takes actions: read"
  new_world
  edit "$pr_runs" '.workflow_runs[0].run_attempt = 2'
  edit "$(jobs_of 900)" '.jobs[].run_attempt = 2'
  find_run
  proven_by 900
}
break_file=go-lib/proof-join-run.sh
break_from='[ "$got" = 0 ] || refuse "run $id'
break_to='true || refuse "run $id'
