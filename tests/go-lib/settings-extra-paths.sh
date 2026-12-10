# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check's paths are globs without spaces, one set a task; each goes out as a line of the
# changes action's whole-tree checks.
check() {
  run go-lib/settings.sh 'MODULES=["."]' 'EXTRA_CHECKS=["plain",{"task":"a:b","paths":["tools/**","go.mod"]}]'
  want_exit 0
  grep -qx 'extra-check:a:b tools/\*\*' "$out_dir/output" || fail 'no line for the first glob'
  grep -qx 'extra-check:a:b go.mod' "$out_dir/output" || fail 'no line for the second glob'
  run go-lib/settings.sh 'MODULES=["."]' 'EXTRA_CHECKS=["plain"]'
  grep -q extra-paths "$out_dir/output" && fail 'an output with no path-gated entry'
  local p
  for p in '[]' '"a"' '[""]' '["a b"]' '["a\nb"]' '[1]' null; do
    run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"paths\":$p}]"
    want_exit 1
    want_says 'go-lib: refused: extra-checks holds paths that are not a list of globs without spaces'
  done
  run go-lib/settings.sh 'MODULES=["."]' 'CHECKS_OS=["ubuntu-latest","windows-latest"]' \
    'EXTRA_CHECKS=[{"task":"a","paths":["x"]},{"task":"a","systems":["windows-latest"]}]'
  want_exit 1
  want_says 'go-lib: refused: extra-checks names one task with two different paths'
}
break_file=go-lib/settings.sh
break_from='all(.[]; type == "string" and test('
break_to='all(.[]; true or test('
