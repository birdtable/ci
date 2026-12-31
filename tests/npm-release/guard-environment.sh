# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an environment that is empty or blank is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 ENVIRONMENT=
  refused 'guard: refused: environment is empty: publish would run in no environment'
  guard v1.4.0 ENVIRONMENT=$' \n'
  refused 'guard: refused: environment is empty: publish would run in no environment'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='filled "${ENVIRONMENT:-}"'
break_to='true'
