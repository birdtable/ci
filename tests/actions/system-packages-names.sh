# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's system-packages (packages.sh): every entry is a Debian package name, with =version or
# without, checked before anything runs and on every runner, so nothing reaches apt-get as an option, a
# path, a pattern or a release.
break_file=actions/setup-go-lib/packages.sh
break_from='[[ $p =~ ^[a-z0-9][a-z0-9+.-]*[a-z0-9+.](=[A-Za-z0-9]([A-Za-z0-9.+~:-]*[A-Za-z0-9.+~:])?)?$ ]] || {'
break_to='true || {'
check() {
  mkdir -p "$out_dir"
  stub_cmd sudo 'echo "sudo $*" >>"$APT_LOG"; exec "$@"'
  stub_cmd apt-get 'echo "apt-get $*" >>"$APT_LOG"'
  local bad
  for bad in -oAPT::Get::AllowUnauthenticated=1 --allow-downgrades ./local.deb /tmp/x.deb 'libgtk*' 'libgtk-3-dev/noble' Libgtk 'pkg=' 'pkg==1' 'a;b' 'x' libfoo- 'pkg=1.0-'; do
    : >"$out_dir/apt"
    run actions/setup-go-lib/packages.sh "SYSTEM_PACKAGES=pkg-config $bad" RUNNER_OS_NAME=Linux "APT_LOG=$out_dir/apt"
    want_exit 1
    want_says "system-packages holds '$bad', which is not a Debian package name"
    [ ! -s "$out_dir/apt" ] || fail "'$bad' reached apt-get: $(cat "$out_dir/apt")"
  done
  run actions/setup-go-lib/packages.sh 'SYSTEM_PACKAGES=--reinstall' RUNNER_OS_NAME=Windows "APT_LOG=$out_dir/apt"
  want_exit 1
  want_says "system-packages holds '--reinstall'"
}
