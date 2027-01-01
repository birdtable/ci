# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a dry-run that is neither true nor false is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local v
  answers "$public"
  for v in '' yes True; do
    guard v1.4.0 "DRY_RUN=$v"
    refused "guard: refused: dry-run is '$v', neither true nor false"
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='  true | false) ;;'
break_to='  *) ;;'
