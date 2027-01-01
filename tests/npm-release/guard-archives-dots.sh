# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an archives that is . or .. is refused, and GitHub is not asked.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers "$public"
  guard v1.4.0 ARCHIVES=.
  refused "guard: refused: archives is '.', not a folder of its own"
  guard v1.4.0 ARCHIVES=..
  refused "guard: refused: archives is '..', not a folder of its own"
  no_calls
}
break_file=go-lib/npm-release.sh
break_from='  . | ..)'
break_to='  none)'
