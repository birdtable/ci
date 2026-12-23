# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Two tries that hang, deaf to the soft signal: the hard kill ends each, red with the mirrors named, and
# nothing is left running.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='timeout --kill-after="$kill_after" "$limit"'
break_to='timeout "$limit"'
check() {
  deps_stubs
  local start=$SECONDS p
  deps_run "NPX_PLAN=hang hang"
  [ $((SECONDS - start)) -lt 10 ] || fail "took $((SECONDS - start)) s: the tries were not cut"
  want_exit 1
  want_says 'the package mirrors did not deliver'
  while read -r p; do ! kill -0 "$p" 2>/dev/null || fail "process $p is still running"; done <"$out_dir/pids"
}
