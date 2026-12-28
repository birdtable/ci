# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: of go test's output, the log has each line that is, whole, of one of the
# forms, and no other line: not one that starts as a form does and goes on, one that names another
# package, a panic, a workflow command, a line with a NUL in it, or a last line with no end.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
shown=(
  'fuzz: elapsed: 0s, gathering baseline coverage: 0/9 completed'
  'fuzz: elapsed: 1s, gathering baseline coverage: 9/9 completed, now fuzzing with 4 workers'
  'fuzz: elapsed: 0s, testing seed corpus: 0/9 completed'
  'fuzz: elapsed: 1s, testing seed corpus: 9/9 completed, now fuzzing with 4 workers'
  'fuzz: elapsed: 3s, execs: 102400 (34130/sec), new interesting: 7 (total: 16)'
  'fuzz: elapsed: 1m3s, execs: 102400 (34130/sec)'
  'fuzz: elapsed: 1h0m0s, minimizing'
  $'ok  \texample.com/m/a\t30.512s'
  $'ok  \texample.com/m/a\t0.004s [no tests to run]'
  $'ok  \texample.com/m/a\t0.004s [no fuzz tests to fuzz]'
  $'FAIL\texample.com/m/a\t1.204s'
  $'FAIL\texample.com/m/a [build failed]'
  $'FAIL\texample.com/m/a [setup failed]'
  'FAIL'
  'PASS'
  'testing: warning: no tests to run'
  'testing: warning: no fuzz tests to fuzz'
)
held=(
  "ok $word"
  $'ok  \t'"$word"$'\t1.000s'
  $'ok  \texample.com/m/a\t'"$word"
  $'ok  \texample.com/m/a\t1.000s '"$word"
  $'ok  \texample.com/m/a\t1.000s ['"$word]"
  $'ok  \texampleXcom/m/a\t1.000s'
  $'FAIL\t'"$word"$'\t1.000s'
  $'FAIL\t'"$word [build failed]"
  $'FAIL\texample.com/m/a/'"$word"$'\t1.000s'
  "FAIL $word"
  "FAIL: $word"
  "PASS$word"
  "$word PASS"
  "testing: warning: $word"
  "testing: warning: no tests to run $word"
  "fuzz: elapsed: $word"
  "fuzz: elapsed: 3s, $word"
  "fuzz: elapsed: 3s, execs: 1 (1/sec), new interesting: 1 (total: 1) $word"
  "fuzz: minimizing 34-byte failing input file $word"
  "--- FAIL: FuzzOne (0.02s)"
  "        a_test.go:9: input $word"
  "panic: $word [recovered]"
  "goroutine 7 [running]:"
  "::error title=x::$word"
  "::warning::$word"
)
check() {
  targets 'cat "${0%/*}/lines"; printf "PASS\0%s\nPASS %s" "$word" "$word"; exit 1' FuzzOne
  printf '%s\n' "${shown[@]}" "${held[@]}" >"$stub/lines"
  fuzz VISIBILITY=public
  want_exit 1
  want_no_word
  local l
  for l in "${shown[@]}"; do want_line "$l"; done
  want_not_says 'exampleXcom'
  want_not_says 'goroutine'
  want_not_says '--- FAIL'
  want_line "::error title=go-lib::fuzz: example.com/m/a FuzzOne failed: no input was saved; go test's other output is not shown"
  # The log is fuzz.sh's own three lines and the forms.
  [ "$(wc -l <"$out_dir/log")" -eq $((${#shown[@]} + 3)) ] || { fail "the log: want $((${#shown[@]} + 3)) lines"; log_lines; }
}
break_file=go-lib/fuzz.sh
break_from='  tr '"'\0' '\1'"' <"$out" | LC_ALL=C grep -aE -e "$shown"'
break_to='  cat "$out"'
