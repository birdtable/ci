# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With no name to read every macOS job runs: an empty change, a base that is no commit of this
# repository (a new branch's push gives zeros), none at all, and a git that fails.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  local zeros=0000000000000000000000000000000000000000
  base_with docs/a.md
  judge_range "$base" "$base" canary.yml
  want_all 'no changed file was found'
  judge_range "$zeros" "$base" canary.yml
  want_all 'the base has no table'
  judge_range '' "$base" canary.yml
  want_all 'the base or the head is not a full commit id'
  judge_range "$base" "$zeros" canary.yml
  want_all 'git cannot say what changed'
}
# An empty answer is read as a change that reaches no job.
break_file=tools/mac-units/run.sh
break_from='elif [ ! -s "$work/names" ]; then'
break_to='elif false; then'
