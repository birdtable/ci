# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A runner that is not GitHub's keeps its mirror list, and the log says there is no other.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='[ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] && '
break_to=''
check() {
  deps_stubs
  deps_run "NPX_PLAN=hang serve" RUNNER_ENVIRONMENT=self-hosted
  want_exit 0
  want_says 'no other mirror for this runner'
  grep -q azure "$out_dir/etc/apt-mirrors.txt" || fail "the mirror list was rewritten"
  ! grep -q '^sudo tee' "$out_dir/calls" || fail "a file was written as root"
}
