# shellcheck shell=bash disable=SC2034,SC2154
# A file moved out of a job's folder, with no word changed, runs that job: both names are read.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  base_with tests/node-fixture/prepare.sh
  mkdir -p "$work/docs"
  mv "$work/tests/node-fixture/prepare.sh" "$work/docs/prepare.sh"
  judge canary.yml
  want_left "${all_canary/node-prepare /}"
}
# git gives a renamed file's new name alone.
break_file=tools/mac-units/run.sh
break_from='--name-only --no-renames'
break_to='--name-only --find-renames'
