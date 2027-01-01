# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a tag that names another commit than the run's is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 GIT_SHA=$other
  refused "guard: refused: v1.4.0 is at $sha, and the run is at $other"
}
break_file=go-lib/npm-release.sh
break_from='[ "$sha" = "$GIT_SHA" ]'
break_to='[ -n "$sha" ]'
