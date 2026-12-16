# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# table.sh's fences: a table, and the diff, sit in a fence one backtick longer than the longest run of
# backticks in them (three at least), so a log line cannot close the fence and be read as markdown (a
# link, an image, an @mention) in the summary or the comment.
# shellcheck source=tests/ref-against-base/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
check() {
  side ref 0 - 'budget:' 'plain'
  side base 0 - 'budget:' 'plain'
  table
  has summary.md '```'
  has_not summary.md '````'

  side ref 0 - 'budget:' '````' '![x](https://example.com/x.png) @someone' '``````'
  side base 0 - 'budget:' 'x ```` y'
  table
  want_exit 0
  # The ref's table holds a run of six: its fence is seven. The base's holds four: five.
  has summary.md '```````'
  has summary.md '`````'
  has summary.md '```````diff'
  local n
  n=$(grep -cxF '```````' "$work/out/summary.md") || true
  [ "$n" = 3 ] || fail "summary.md: want the seven-backtick fence 3 times (ref's open and close, the diff's close), got $n"
}
break_file=ref-against-base/table.sh
break_from='printf '"'"'%*s'"'"' "$((m + 1))"'
break_to='printf '"'"'%*s'"'"' "$m"'
