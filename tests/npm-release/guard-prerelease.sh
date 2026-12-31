# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a release marked a prerelease is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers '{"tag_name":"v1.4.0","draft":false,"prerelease":true}'
  guard v1.4.0
  refused 'guard: refused: the release of v1.4.0 is marked a prerelease'
}
break_file=go-lib/npm-release.sh
break_from='held '\''.prerelease == false'\'''
break_to='held true'
