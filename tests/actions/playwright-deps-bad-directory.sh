# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A directory outside the working one is red before anything runs as root.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='//* | */../*) red'
break_to='//nothing) red'
check() {
  deps_stubs
  deps_run DIR=..
  want_exit 1
  [ ! -s "$out_dir/calls" ] || fail "DIR=.. reached: $(cat "$out_dir/calls")"
}
