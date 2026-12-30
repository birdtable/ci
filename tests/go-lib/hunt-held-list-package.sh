# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# In the list by name of a held run, a package whose name has not the shape of an import path is ?.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  local odd="said:$word"
  {
    ev run "$odd" TestA
    ev pass "$odd" TestA
    ev pass "$odd" ''
  } >"$work/e.jsonl"
  counts HUNT=true HUNT_VISIBILITY=public NAMES=true
  want_status 0
  no_word
  log_has 'pass ? TestA'
}
break_file=actions/test-counts/run.sh
break_from='if $hold then pkg else listed end'
break_to='listed'
