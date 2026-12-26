# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Stand-ins for the system-packages cases of actions/setup-go-lib/packages.sh that count its tries: sudo,
# dpkg and apt-get on PATH. APT_PLAN names one behaviour a call of apt-get, an update or an install: ok, slow
# (a second, then ok), hang (deaf to the soft signal) or fail.
apt_stubs() {
  mkdir -p "$out_dir/etc/sources.list.d"
  rm -f "$out_dir"/calls "$out_dir"/apt.n "$out_dir"/pids
  : >"$out_dir/calls"
  printf 'http://azure.archive.ubuntu.com/ubuntu/\tpriority:1\n' >"$out_dir/etc/apt-mirrors.txt"
  printf 'Types: deb\nURIs: mirror+file:%s\n' "$out_dir/etc/apt-mirrors.txt" >"$out_dir/etc/sources.list.d/ubuntu.sources"
  stub_cmd sudo 'echo "sudo $*" >>"$CALLS"; exec "$@"'
  stub_cmd dpkg 'echo "dpkg $*" >>"$CALLS"'
  stub_cmd apt-get 'n=$(cat "$STATE/apt.n" 2>/dev/null || echo 0); echo $((n + 1)) >"$STATE/apt.n"
plan=($APT_PLAN); echo "apt-get $*" >>"$CALLS"
case ${plan[$n]:-ok} in
slow) sleep 1 ;;
hang) trap "" TERM; echo $$ >>"$STATE/pids"; sleep 8 ;;
fail) exit 100 ;;
esac'
}

apt_run() { # $@ NAME=value, over the defaults of a hosted runner
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=zsh RUNNER_OS_NAME=Linux RUNNER_ENVIRONMENT=github-hosted \
    APT_TRY_SECONDS=2 APT_KILL_SECONDS=1 "APT_ETC=$out_dir/etc" "CALLS=$out_dir/calls" "STATE=$out_dir" APT_PLAN=ok "$@"
}

calls() { grep -c "^$1" "$out_dir/calls" || true; }
