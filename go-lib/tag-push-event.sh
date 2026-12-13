#!/usr/bin/env bash
# tag-push-event: each job of tag-push.yml refuses a pull request. A pull request's head is code
# the repository did not review, and this workflow pushes tags; it runs on a push, a dispatch, a
# schedule or a release. Its page: docs/tag-push.md.
#
# In (environment): JOB (the job's name, for the message), EVENT_NAME (github.event_name, the
# caller's).
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"

case ${EVENT_NAME:-} in
'') refuse "no event name: github.event_name is empty" ;;
pull_request*) refuse "the event is $EVENT_NAME: tag-push runs on a push, a dispatch, a schedule or a release, never on a pull request" ;;
esac
echo "tag-push: ${JOB:-job}: event $EVENT_NAME"
