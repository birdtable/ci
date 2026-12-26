# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A good first try runs once and touches neither dpkg nor the mirror list, and one that fails by itself is
# red at once, with the call that failed and no word on the clock: only a cut try has a second.
# shellcheck source=tests/actions/system-packages-common.sh
. "$suite_dir/system-packages-common.sh"
break_file=actions/setup-go-lib/packages.sh
break_from='if [ "$cut" = 1 ]; then
  mend_dpkg'
break_to='if true; then
  mend_dpkg'
once() { # the plan, the exit, the calls of apt-get
  apt_stubs
  apt_run "APT_PLAN=$1"
  want_exit "$2"
  want_not_says 'the clock cut'
  [ "$(calls apt-get)" = "$3" ] || fail "'$1' wants $3 calls of apt-get: $(cat "$out_dir/calls")"
  [ "$(calls dpkg)" = 0 ] || fail "'$1' ran dpkg: $(cat "$out_dir/calls")"
  grep -q azure "$out_dir/etc/apt-mirrors.txt" || fail "'$1' rewrote the mirror list"
}
check() {
  once 'ok ok' 0 2
  want_says 'system packages installed'
  once 'ok fail' 1 2
  want_says 'apt-get install of zsh failed'
  once fail 1 1
  want_says 'apt-get update failed'
}
