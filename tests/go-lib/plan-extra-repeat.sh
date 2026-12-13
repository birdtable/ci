# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check entry with repeat is that many jobs of the one task on a system, numbered from 1, and an
# entry with none is one job numbered 0.
check() {
  local rows
  rows=$(bash -c 'source "$1/go-lib/lib.sh"; extra_checks "$2"' _ "$CI" '[{"task":"a","repeat":3},"b"]') || fail "extra_checks refused a repeat"
  [[ $(jq -c '[.[] | [.task, .rep]]' <<<"$rows") == '[["a",1],["a",2],["a",3],["b",0]]' ]] ||
    fail "rows: want a #1 to #3 and b #0, got $rows"
}
break_file=go-lib/lib.sh
break_from='range(1; ($e.repeat | floor) + 1)'
break_to='range(1; 2)'
