# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a GitHub that does not answer is refused as that, not as a release that is not there.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers
  stub_cmd gh "case \"\$*\" in
*/git/ref/*) echo '{\"object\":{\"type\":\"tag\"}}' ;;
*/commits/*) echo $sha ;;
*) echo 'gh: Bad Gateway (HTTP 502)' >&2; exit 1 ;;
esac"
  guard v1.4.0
  refused 'guard: refused: GitHub did not answer for the release of v1.4.0: gh: Bad Gateway (HTTP 502)'
}
break_file=go-lib/npm-release.sh
break_from='*'\''HTTP 404'\''*)'
break_to='*)'
