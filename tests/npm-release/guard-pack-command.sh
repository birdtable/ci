# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a pack-command that is empty or blank is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 PACK_COMMAND=
  refused 'guard: refused: pack-command is empty'
  guard v1.4.0 PACK_COMMAND=$' \n'
  refused 'guard: refused: pack-command is empty'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='filled "${PACK_COMMAND:-}"'
break_to='true'
