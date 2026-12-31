# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an archives that names a folder of birdtable/ci's own is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local a
  answers "$public"
  for a in birdtable-ci artifacts api-calls api-calls-out; do
    guard v1.4.0 "ARCHIVES=$a"
    refused "guard: refused: archives is '$a', a folder birdtable/ci's own files take"
  done
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='  birdtable-ci | artifacts | api-calls | api-calls-out)'
break_to='  none)'
