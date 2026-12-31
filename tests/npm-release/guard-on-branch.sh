# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a run on a branch is refused, on one with the tag's name too, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 REF_TYPE=branch
  refused 'guard: refused: the run is on branch v1.4.0, not on the tag v1.4.0'
  guard v1.4.0 REF_TYPE=branch REF_NAME=main
  refused 'guard: refused: the run is on branch main, not on the tag v1.4.0'
  guard v1.4.0 REF_TYPE= REF_NAME=
  refused 'guard: refused: the run is on no ref, not on the tag v1.4.0'
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='[ "${REF_TYPE:-}" != tag ]'
break_to='false'
