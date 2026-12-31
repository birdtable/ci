# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a publish-command that is empty or blank is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 PUBLISH_COMMAND=
  refused 'guard: refused: publish-command is empty'
  guard v1.4.0 PUBLISH_COMMAND=$' \n'
  refused 'guard: refused: publish-command is empty'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='filled "${PUBLISH_COMMAND:-}"'
break_to='true'
