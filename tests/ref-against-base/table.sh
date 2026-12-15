# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# table.sh: each side's table is its log's lines after the first marker line and before the first end
# line, carriage returns dropped, blank lines around it and its common indent taken off; the summary
# names each side's ref, commit and exit, and holds the diff -u of base's table against ref's; the
# outputs say changed, each side's status and whether it saved its fixtures; a side with no marker line,
# or no log at all, has no table and no diff.
# shellcheck source=tests/ref-against-base/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
check() {
  side ref 0 success 'go: downloading x' 'budget:' '' '    files 12' '    rows   7' '' 'end' 'files 99'
  side base 1 success 'budget:' "$(printf '    files 10\r')" '    rows   7' 'end'
  table
  want_exit 0
  want_out changed true
  want_out ref-status 0
  want_out base-status 1
  want_out ref-saved true
  want_out base-saved true
  has summary.md '## budget, ref against base'
  has summary.md '**ref** `feature/x` at 1111111111111111111111111111111111111111: exit 0'
  has summary.md '**base** `main` at 2222222222222222222222222222222222222222: exit 1, red'
  has summary.md 'files 12'
  has summary.md 'rows   7'
  has summary.md '-files 10'
  has summary.md '+files 12'
  has summary.md ' rows   7'
  has summary.md '```diff'
  has_not summary.md 'files 99'
  has_not summary.md 'downloading'
  has_not summary.md $'\r'
  has_not summary.md '--- '
  has comment.md '[The run](https://github.com/o/r/actions/runs/1)'

  # The same table on both sides, a red one's fixtures not saved, and no end pattern: to the log's end.
  side ref 2 failure 'budget:' '  a 1' '  b 2'
  side base 0 success 'budget:' '  a 1' '  b 2'
  table END=
  want_out changed false
  want_out ref-status 2
  want_out ref-saved false
  has summary.md '**ref against base**: the two tables are the same'

  # A side with no marker line, and one with no artifact at all.
  side ref 0 success 'no table here'
  rm -rf "$work/in/base"
  table
  want_exit 0
  want_out changed ''
  want_out base-status ''
  want_out base-saved false
  has summary.md '**base** `main` at 2222222222222222222222222222222222222222: made no log'
  has summary.md '_no table: no line after the marker, see the side'"'"'s log_'
  has summary.md '**ref against base**: no diff, since a side has no table'

  # A status or saved file holding more than its word is read for the word alone.
  side ref '0; rm -rf /' 'success
x' 'budget:' 'a'
  side base '$(id)1' 'nope' 'budget:' 'a'
  table
  want_out ref-status 0
  want_out base-status 1
  want_out base-saved false
}
break_file=ref-against-base/table.sh
break_from='head -n "$((n - 1))" "$OUT/rest"'
break_to='cat "$OUT/rest"'
