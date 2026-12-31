# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a release that says it is a draft, or does not say, is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers '{"tag_name":"v1.4.0","draft":true,"prerelease":false}'
  guard v1.4.0
  refused 'guard: refused: the release of v1.4.0 is a draft: publish it first'
  answers '{"tag_name":"v1.4.0","prerelease":false}'
  guard v1.4.0
  refused 'guard: refused: the release of v1.4.0 is a draft: publish it first'
}
break_file=go-lib/npm-release.sh
break_from='held '\''.draft == false'\'''
break_to='held true'
