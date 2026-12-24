# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A second try that fails by itself, after a cut first one, is red with its own exit: no word on the mirrors.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='attempt 2
[ "$status" != 0 ] || exit 0
[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"'
break_to='attempt 2
[ "$status" != 0 ] || exit 0'
check() {
  deps_stubs
  deps_run "NPX_PLAN=hang fail"
  want_exit 7
  want_says 'playwright install-deps failed with exit 7'
  want_not_says 'package mirrors'
  [ "$(tries)" = 2 ] || fail "want two tries, got $(tries)"
}
