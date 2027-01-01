# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: an answer that is not the release of the tag is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers '{"tag_name":"v1.3.0","draft":false,"prerelease":false}'
  guard v1.4.0
  refused "guard: refused: GitHub's answer is not the release of v1.4.0"
  answers 'not json'
  guard v1.4.0
  refused "guard: refused: GitHub's answer is not the release of v1.4.0"
}
break_file=go-lib/npm-release.sh
break_from='held '\''.tag_name == $tag'\'''
break_to='held true'
