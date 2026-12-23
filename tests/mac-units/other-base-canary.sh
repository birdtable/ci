# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# canary leaves a job out only on a pull request to main, by its exact name. On any other base it reads no
# base, and so every macOS job runs (base-script): the green would stand when the pull request is moved to main.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  want_base canary.yml "$(pull_to main)" "$b1"
  want_base canary.yml "$(pull_to other)" ''
  want_base canary.yml "$(pull_to x/main "$c1")" ''
  want_base canary.yml "$(pull_to Main)" ''
}
# The name is compared with no look at its letter case.
break_file=.github/workflows/canary.yml
break_from='[ "$BASE_REF" = main ] || BASE='
break_to='shopt -s nocasematch; [[ $BASE_REF == main ]] || BASE='
