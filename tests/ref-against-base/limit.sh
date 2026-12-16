# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# table.sh's comment: the summary and a link to the run while it fits a comment; past the limit, the
# title and a pointer to the run's summary alone, and the summary keeps the tables.
# shellcheck source=tests/ref-against-base/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
check() {
  side ref 0 - 'budget:' 'row 1' 'row 2'
  side base 0 - 'budget:' 'row 1'
  table COMMENT_LIMIT=100000
  has comment.md '+row 2'
  table COMMENT_LIMIT=200
  want_exit 0
  has comment.md 'The tables are too long for a comment: they are in [the run'"'"'s summary](https://github.com/o/r/actions/runs/1).'
  has_not comment.md 'row 1'
  has summary.md '+row 2'
  [ "$(wc -c <"$work/out/comment.md")" -le 200 ] || fail "comment.md: over the limit of 200"
}
break_file=ref-against-base/table.sh
break_from='-gt "$limit"'
break_to='-gt 99999999'
