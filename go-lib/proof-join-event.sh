#!/usr/bin/env bash
# proof-join-event: each job of proof-join.yml refuses a pull request. A pull request's head is code the repository
# did not review, two of the jobs run the caller's scripts, and a proof is joined for a release. Its page:
# docs/proof-join.md.
#
# In (environment): JOB (the job's name, for the message), EVENT_NAME (github.event_name, the caller's).
set -uo pipefail
# shellcheck source=go-lib/proof-join-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/proof-join-lib.sh"

case ${EVENT_NAME:-} in
'') refuse "no event name: github.event_name is empty" ;;
pull_request*) refuse "the event is $EVENT_NAME: proof-join runs on a push, a dispatch, a schedule or a release, never on a pull request" ;;
esac
say "event $EVENT_NAME"
