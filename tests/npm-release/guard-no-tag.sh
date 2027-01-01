# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: no tag is refused where dry-run is not true, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard ''
  refused 'guard: refused: no tag is named, and dry-run is not true'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[ -n "${TAG:-}" ] || [ "$DRY_RUN" = true ]'
break_to='true'
