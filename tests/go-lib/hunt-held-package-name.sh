# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A package named by a line of text is ? in the list, the annotations, the summary, the held line and
# the deadline line; of a name with a space, the part before it counts.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  local odd="said:$word"
  {
    ev run "$odd" TestA
    ev fail "$odd" TestA
    ev fail "$odd" ''
    ev start "$pa $word" ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public HUNT_TASK=true NAMES=true
  want_status 1
  no_word
  log_has 'fail ? TestA'
  log_has 'failed (1): ? TestA'
  log_has 'the output of ? is held back'
  log_has "package started and never ended (1), the stream is cut: $pa"
  grep -qF '| failed | `?` | `TestA` |' "$out_dir/summary" || fail "the summary does not show the package as ?"
  stub_cmd task "cat '$work/p.jsonl' >>\"\$CI_TEST_JSON\"; exit 1"
  {
    ev start "$odd" ''
    ev output "$odd" '' 'panic: test timed out after 1s'
  } >"$work/p.jsonl"
  run go-lib/test.sh TASK=hunt POLL=0.1 HUNT_VISIBILITY=public CI_TEST_JSON="$work/t.jsonl"
  no_word
  log_has 'unit: deadline: unit passed 600s (): ?'
}
break_file=go-lib/names.sh
break_from='or test("[^A-Za-z0-9._~/+-]")'
break_to='or false'
