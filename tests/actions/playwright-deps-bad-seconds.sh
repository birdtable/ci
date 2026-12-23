# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Seconds that are not a whole number are red before anything runs as root.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='|| red "try-seconds is not'
break_to='|| true "try-seconds is not'
check() {
  local s
  for s in 0 1.5 5m; do
    deps_stubs
    deps_run "TRY_SECONDS=$s"
    want_exit 1
    want_says 'try-seconds is not a whole number'
  done
}
