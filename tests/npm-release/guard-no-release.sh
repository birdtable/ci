# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a tag with no release GitHub shows is refused, and the line says that a draft is not shown.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers
  guard v1.4.0
  refused 'guard: refused: GitHub shows no release of v1.4.0 in birdtable/skein: there is none, or it is a draft, which a token that only reads does not find by its tag'
}
break_file=go-lib/npm-release.sh
break_from='if ! release=$('
break_to='if release=$('
