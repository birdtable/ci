# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# As go-lib/release-container.sh runs it, root in a container with no sudo and no mirror list: a hung first
# try is cut and the second installs, sudo is never called and no mirror list is made.
# shellcheck source=tests/actions/system-packages-common.sh
. "$suite_dir/system-packages-common.sh"
break_file=actions/setup-go-lib/packages.sh
break_from='[ -z "$sudo" ] || root=("$sudo")'
break_to='root=(sudo)'
check() {
  apt_stubs
  rm "$out_dir/etc/apt-mirrors.txt" "$out_dir/etc/sources.list.d/ubuntu.sources"
  echo 'deb http://archive.ubuntu.com/ubuntu/ jammy main' >"$out_dir/etc/sources.list"
  apt_run SUDO= RUNNER_ENVIRONMENT= "APT_PLAN=ok hang ok ok"
  want_exit 0
  want_says 'no other mirror for this runner'
  want_says 'system packages installed'
  [ "$(calls apt-get)" = 4 ] || fail "want two tries of two calls: $(cat "$out_dir/calls")"
  [ "$(calls sudo)" = 0 ] || fail "sudo was called: $(cat "$out_dir/calls")"
  [ ! -e "$out_dir/etc/apt-mirrors.txt" ] || fail "a mirror list was made"
}
