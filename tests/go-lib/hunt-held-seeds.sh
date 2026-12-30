# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A target that only runs its stored seeds, as an ordinary go test does, is a target: its output is held
# back.
# shellcheck source=tests/go-lib/hunt-held-common.sh
. "$suite_dir/hunt-held-common.sh"
check() {
  in_work true
  {
    ev run $pa FuzzS
    ev run $pa 'FuzzS/seed#0'
    ev output $pa 'FuzzS/seed#0' "x_test.go:9: seed $word"
    ev fail $pa 'FuzzS/seed#0'
    ev fail $pa FuzzS
    ev fail $pa ''
  } >"$work/e.jsonl"
  local h
  for h in true yes ''; do
    counts "HUNT=$h" HUNT_VISIBILITY=public
    want_status 1
    no_word
  done
}
break_file=actions/test-counts/run.sh
break_from='select($all or (.Test // "" | tostring | startswith("Fuzz")))'
break_to='select($all)'
