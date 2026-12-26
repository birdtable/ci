# shellcheck shell=bash disable=SC2034,SC2154
# A file that one job reads runs that job alone. cgo-defaults.sh is engine-darwin's, though its folder is
# on the none list; and a file of go-proc's row says nothing of canary.yml's jobs that do not read it.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  base_with docs/a.md
  put tests/actions/canary/cgo-defaults.sh new
  judge canary.yml
  want_left "${all_canary/ engine-darwin/}"
  judge_range "$base" "$head" standard-test.yml
  want_left go-proc
  base_with docs/a.md
  put actions/setup-go-lib/action.yml new
  judge canary.yml
  want_left 'node-prepare make-lib-workflow artifacts'
  judge_range "$base" "$head" standard-test.yml
  want_left ''
  want_out line 'macOS: every job runs: each reads a changed file'
}
# engine-darwin's row loses the script.
break_file=tools/mac-units/units.txt
break_from=' tests/actions/canary/cgo-defaults.sh'
break_to=''
