# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push-tasks.sh: the tasks get CI_INPUT_FILE, input-artifact's checked file, and it is unset when the call
# names none.
check() {
  stub_cmd task 'echo "input ${CI_INPUT_FILE-unset}"'
  run go-lib/tag-push-tasks.sh TASKS=release CI_INPUT_FILE=/tmp/f
  want_exit 0
  want_says 'input /tmp/f'
  run go-lib/tag-push-tasks.sh TASKS=release CI_INPUT_FILE=
  want_exit 0
  want_says 'input unset'
}
break_file=go-lib/tag-push-tasks.sh
break_from='[ -n "${CI_INPUT_FILE:-}" ] || unset CI_INPUT_FILE'
break_to=':'
