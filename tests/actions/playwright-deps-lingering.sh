# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A descendant that ignores the soft signal and holds the output open does not hold the try past its clock:
# it returns in time and the second try runs.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='>"$log" 2>&1
  status=$?'
break_to='2>&1 | tee "$log"
  status=${PIPESTATUS[0]}'
check() {
  deps_stubs
  local start=$SECONDS took p
  deps_run "NPX_PLAN=linger serve"
  took=$((SECONDS - start))
  # The descendant is meant to live on: the case ends it.
  while read -r p; do kill -9 "$p" 2>/dev/null || true; done <"$out_dir/pids"
  [ "$took" -lt 6 ] || fail "took $took s: the try waited for what outlived it"
  want_exit 0
  want_says 'try 1: served by: slow.example exit 124'
  want_says 'try 2: served by: fast.example exit 0'
}
