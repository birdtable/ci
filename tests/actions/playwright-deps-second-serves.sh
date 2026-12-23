# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A first try that hangs is cut, and the second serves from the other mirror: green, both named.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='attempt 2
'
break_to='false
'
check() {
  deps_stubs
  deps_run "NPX_PLAN=hang serve"
  want_exit 0
  want_says 'try 1: served by: slow.example exit'
  want_says 'try 2: served by: fast.example exit 0'
  grep -q 'https://archive.ubuntu.com/ubuntu/' "$out_dir/etc/apt-mirrors.txt" || fail "the mirror list was not rewritten"
}
