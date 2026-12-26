# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Two tries that hang are both cut: red with a line that names the clock and not the package, no third try,
# and nothing is left running.
# shellcheck source=tests/actions/system-packages-common.sh
. "$suite_dir/system-packages-common.sh"
break_file=actions/setup-go-lib/packages.sh
break_from='if [ "$cut" = 1 ]; then
  echo "::error'
break_to='if false; then
  echo "::error'
check() {
  local p
  apt_stubs
  apt_run "APT_PLAN=ok hang ok hang"
  want_exit 1
  want_says 'the clock cut both tries, each after 2 s'
  want_not_says 'install of zsh failed'
  [ "$(calls apt-get)" = 4 ] || fail "want two tries of two calls: $(cat "$out_dir/calls")"
  while read -r p; do ! kill -0 "$p" 2>/dev/null || fail "process $p is still running"; done <"$out_dir/pids"
}
