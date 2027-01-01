# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# proof-join-event.sh: a push, a dispatch, a schedule and a release run; pull_request and every event whose name
# starts so, and an empty event name, are refused, in each of the three jobs.
check() {
  for e in push workflow_dispatch schedule release; do
    run go-lib/proof-join-event.sh JOB=source "EVENT_NAME=$e"
    want_exit 0
  done
  for job in source fetch join; do
    for e in pull_request pull_request_target pull_request_review; do
      run go-lib/proof-join-event.sh "JOB=$job" "EVENT_NAME=$e"
      want_exit 1
      want_says "$job: the event is $e: proof-join runs on a push, a dispatch, a schedule or a release, never on a pull request"
    done
  done
  run go-lib/proof-join-event.sh JOB=source EVENT_NAME=
  want_exit 1
  want_says 'no event name'
}
break_file=go-lib/proof-join-event.sh
break_from='pull_request*)'
break_to='pull_request_x*)'
