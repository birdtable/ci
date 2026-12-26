# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# An install-deps that fails by itself is red with its own exit: no second try, no word on the mirrors.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"

mend_dpkg'
break_to='
mend_dpkg'
check() {
  deps_stubs
  deps_run "NPX_PLAN=fail fail"
  want_exit 7
  want_says 'playwright install-deps failed with exit 7'
  want_not_says 'package mirrors'
  [ "$(tries)" = 1 ] || fail "want one try, got $(tries)"
}
