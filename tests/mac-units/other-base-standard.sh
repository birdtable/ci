# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# standard-test leaves go-proc's macOS leg out only on a pull request to main, by its exact name, or a push. A
# pull request on any other base reads no base, though its event has a before as a push's has: every macOS job runs.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  want_base standard-test.yml "$(jq -nc --arg before "$c1" '{event_name: "push", event: {before: $before}}')" "$c1"
  want_base standard-test.yml "$(pull_to main "$c1")" "$b1"
  want_base standard-test.yml "$(pull_to other)" ''
  want_base standard-test.yml "$(pull_to other "$c1")" ''
  want_base standard-test.yml "$(pull_to Main)" ''
}
# The name is compared with no look at its letter case.
break_file=.github/workflows/standard-test.yml
break_from='[ "$BASE_REF" = main ] || BASE='
break_to='{ shopt -s nocasematch; [[ $BASE_REF == main ]]; } || BASE='
