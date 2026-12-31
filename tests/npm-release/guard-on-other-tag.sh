# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a run on another tag is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 REF_NAME=v1.3.0
  refused 'guard: refused: the run is on tag v1.3.0, not on the tag v1.4.0'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[ "${REF_NAME:-}" != "$TAG" ]'
break_to='false'
