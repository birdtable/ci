# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh in a public run: a target that fails with no line, one line or 300 lines that are of no form
# gives the same red line, and the same log and summary, whole.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  local n i first_log='' first_summary=''
  targets 'cat "${0%/*}/lines"; echo FAIL; exit 1' FuzzOne
  for n in 0 1 300; do
    for ((i = 0; i < n; i++)); do echo "input $word"; done >"$stub/lines"
    fuzz VISIBILITY=public
    want_exit 1
    want_no_word
    want_line "::error title=go-lib::fuzz: example.com/m/a FuzzOne failed: no input was saved; go test's other output is not shown"
    if [ "$n" = 0 ]; then
      first_log=$(cat "$out_dir/log") first_summary=$(cat "$out_dir/summary")
      continue
    fi
    [ "$(cat "$out_dir/log")" = "$first_log" ] || { fail "the log: want the same with $n lines as with none"; log_lines; }
    [ "$(cat "$out_dir/summary")" = "$first_summary" ] || fail "the summary: want the same with $n lines as with none"
  done
}
break_file=go-lib/fuzz.sh
break_from='  rm -f "$out"
'
break_to='  saved="$(LC_ALL=C grep -acvE -e "$shown" "$out") lines not shown, $saved"
  rm -f "$out"
'
