# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# What go writes to stderr is held back when a fuzz target is among the tests that ran, shown when none
# is; the status is go test's either way. The timeout's line quotes no duration from held output.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  stub_cmd go "if [ \"\$1\" = list ]; then echo example.com/m/a; exit 0; fi
cat \"\$EVENTS\"
echo stderr-$word >&2
exit 1"
  { ev run $pa FuzzY; ev fail $pa FuzzY; } >"$work/fuzz.jsonl"
  ev run $pa TestPlain >"$work/plain.jsonl"
  local go=(go-lib/test.sh POLL=0.1 HUNT_VISIBILITY=public CI_PKGS=./a CI_TEST_JSON="$work/e.jsonl")
  put a/a_test.go 'package a'
  put go.mod 'module example.com/m'
  run "${go[@]}" EVENTS="$work/fuzz.jsonl"
  want_out status 1
  no_word
  log_has 'what go wrote to stderr is held back'
  run "${go[@]}" EVENTS="$work/plain.jsonl"
  want_out status 1
  log_has "stderr-$word"
  { ev run $pa FuzzY; ev output $pa FuzzY "panic: test timed out after 4321s"; ev fail $pa ''; } >"$work/e.jsonl"
  run go-lib/deadline.sh HUNT_VISIBILITY=public TIMEOUT=600s CI_TEST_JSON="$work/e.jsonl"
  want_status 1
  log_has 'passed 600s'
  ! grep -qF 4321 "$out_dir/log" "$out_dir/summary" || fail "the timeout's line quotes held output"
}
break_file='go-lib/test.sh'
break_from='if [ "$fuzzed" = false ]'
break_to='if [ -n "$fuzzed" ]'
