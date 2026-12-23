# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# standard-test leaves go-proc's macOS leg out only on a pull request to main or a push. A pull request on
# any other base reads no base, though its event has a before as a push's has: every macOS job runs.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  want_base standard-test.yml '{"event_name":"push","event":{"before":"c1"}}' c1
  want_base standard-test.yml '{"event_name":"pull_request","event":{"before":"c1","pull_request":{"base":{"ref":"main","sha":"b1"}}}}' b1
  want_base standard-test.yml '{"event_name":"pull_request","event":{"pull_request":{"base":{"ref":"other","sha":"b1"}}}}' ''
  want_base standard-test.yml '{"event_name":"pull_request","event":{"before":"c1","pull_request":{"base":{"ref":"other","sha":"b1"}}}}' ''
}
# A pull request on another base falls through to its event's before.
break_file=.github/workflows/standard-test.yml
break_from="github.event_name == 'push' && github.event.before || github.event.pull_request.base.ref == 'main' && github.event.pull_request.base.sha || ''"
break_to="github.event.pull_request.base.ref == 'main' && github.event.pull_request.base.sha || github.event.before"
