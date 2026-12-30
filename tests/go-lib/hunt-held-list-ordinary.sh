# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A package without a fuzz target is listed by name as in a run that is no hunt, a name with letters of
# another script among them; so is every package in a private run.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzX
    ev pass $pa FuzzX
    ev pass $pa ''
    ev run $pb TestÄber
    ev pass $pb TestÄber
    ev pass $pb ''
  } >"$work/e.jsonl"
  listed() { grep "^test .* $1 " "$out_dir/log"; }
  counts NAMES=true
  want_status 0
  local ordinary all
  ordinary=$(listed $pb)
  all=$(listed '.*')
  grep -qF 'TestÄber' <<<"$ordinary" || fail "no hunt: the list does not name the test"
  counts HUNT=true HUNT_VISIBILITY=public NAMES=true
  [ "$(listed $pb)" = "$ordinary" ] || fail "public: a package without a fuzz target is listed otherwise"
  counts HUNT=true HUNT_VISIBILITY=private HUNT_TASK=true NAMES=true
  [ "$(listed '.*')" = "$all" ] || fail "private: the list is not that of a run that is no hunt"
}
break_file=actions/test-counts/run.sh
break_from='if $hold and ($p | IN($held[])) then ident'
break_to='if $hold then ident'
