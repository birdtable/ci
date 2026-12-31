# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# guard: a lightweight tag is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  answers '{"tag_name":"v1.3.9","draft":false,"prerelease":false}'
  guard v1.3.9
  refused 'guard: refused: v1.3.9 is a lightweight tag'
}
break_file=go-lib/release-tag-lib.sh
break_from='[ "$type" = tag ]'
break_to='[ -n "$type" ]'
