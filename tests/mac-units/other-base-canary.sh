# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# canary leaves a job out only on a pull request to main. On any other base it reads no base, and so
# every macOS job runs (base-script): the green would stand when the pull request is moved to main.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  want_base canary.yml '{"event_name":"pull_request","event":{"pull_request":{"base":{"ref":"main","sha":"b1"}}}}' b1
  want_base canary.yml '{"event_name":"pull_request","event":{"pull_request":{"base":{"ref":"other","sha":"b1"}}}}' ''
  want_base canary.yml '{"event_name":"pull_request","event":{"before":"c1","pull_request":{"base":{"ref":"x/main","sha":"b1"}}}}' ''
}
break_file=.github/workflows/canary.yml
break_from="github.event.pull_request.base.ref == 'main' && github.event.pull_request.base.sha || ''"
break_to='github.event.pull_request.base.sha'
