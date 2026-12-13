# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push-event.sh: a push, a dispatch, a schedule and a release run; a pull_request, a
# pull_request_target (and any pull_request_* event) and an empty event name are refused.
check() {
  for e in push workflow_dispatch schedule release; do
    run go-lib/tag-push-event.sh JOB=make "EVENT_NAME=$e"
    want_exit 0
  done
  for e in pull_request pull_request_target pull_request_review; do
    run go-lib/tag-push-event.sh JOB=push "EVENT_NAME=$e"
    want_exit 1
    want_says "push: the event is $e: tag-push runs on a push, a dispatch, a schedule or a release, never on a pull request"
  done
  run go-lib/tag-push-event.sh JOB=make EVENT_NAME=
  want_exit 1
  want_says 'no event name'
}
break_file=go-lib/tag-push-event.sh
break_from='pull_request*)'
break_to='pull_request_x*)'
