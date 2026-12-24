# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# dpkg's lock held once, then free: the mend is tried again.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='[ "$mended" != 2 ]'
break_to='[ 1 = 1 ]'
check() {
  deps_stubs
  deps_run "NPX_PLAN=hang serve" "DPKG_PLAN=2 0"
  want_exit 0
  want_says 'dpkg --configure -a: exit 0'
}
