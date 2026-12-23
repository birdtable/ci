# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A browser name that is an option or more than a name is red before anything runs as root.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='|| red "browsers holds a name that is not letters, digits and dashes"'
break_to='|| true'
check() {
  local b
  for b in --dry-run 'chromium;id'; do
    deps_stubs
    deps_run "BROWSERS=$b"
    want_exit 1
    [ ! -s "$out_dir/calls" ] || fail "'$b' reached: $(cat "$out_dir/calls")"
  done
}
