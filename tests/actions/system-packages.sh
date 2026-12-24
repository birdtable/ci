# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's system-packages input (packages.sh): empty runs nothing; on Linux one apt-get update, then
# one install of the caller's list with no recommended extras, through sudo; on another runner nothing is
# installed and the log says so; a failed install is red.
break_file=actions/setup-go-lib/packages.sh
break_from='clocked "$left" env DEBIAN_FRONTEND=noninteractive "$apt"'
break_to='clocked "$left" true'
check() {
  mkdir -p "$out_dir/etc/sources.list.d"
  printf 'Types: deb\nURIs: http://archive.ubuntu.com/ubuntu\nSuites: noble\nComponents: main\n' >"$out_dir/etc/sources.list.d/ubuntu.sources"
  stub_cmd sudo 'echo "sudo $*" >>"$APT_LOG"; exec "$@"'
  stub_cmd apt-get 'echo "apt-get $*" >>"$APT_LOG"; [ "${*: -1}" = -q ] || [ -z "${APT_FAIL:-}" ]'
  etc="APT_ETC=$out_dir/etc"

  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES= RUNNER_OS_NAME=Linux "APT_LOG=$out_dir/apt" "$etc"
  want_exit 0
  [ ! -s "$out_dir/apt" ] || fail "an empty list ran apt-get: $(cat "$out_dir/apt")"

  run actions/setup-go-lib/packages.sh "SYSTEM_PACKAGES=libgtk-3-dev
libwebkit2gtk-4.1-dev=2.48.1-0ubuntu0.24.04.1 pkg-config" RUNNER_OS_NAME=Linux "APT_LOG=$out_dir/apt" "$etc"
  want_exit 0
  grep -q '^apt-get .* update -q$' "$out_dir/apt" || fail "no apt-get update: $(cat "$out_dir/apt")"
  grep -q '^apt-get .* install -y -q --no-install-recommends -- libgtk-3-dev libwebkit2gtk-4.1-dev=2.48.1-0ubuntu0.24.04.1 pkg-config$' "$out_dir/apt" ||
    fail "the list was not installed as given: $(cat "$out_dir/apt")"
  grep -q '^sudo timeout --kill-after=10 [0-9]* env DEBIAN_FRONTEND=noninteractive apt-get .* install ' "$out_dir/apt" || fail "the install did not go through sudo, non-interactive: $(cat "$out_dir/apt")"
  want_says 'system packages installed'

  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=libgtk-3-dev RUNNER_OS_NAME=macOS "APT_LOG=$out_dir/apt" "$etc"
  want_exit 0
  [ ! -s "$out_dir/apt" ] || fail "a macOS runner ran apt-get"
  want_says 'this one is macOS: none installed'

  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=libgtk-3-dev RUNNER_OS_NAME=Linux "APT_LOG=$out_dir/apt" "$etc" APT_FAIL=1
  want_exit 1
  want_says 'apt-get install of libgtk-3-dev failed'
}
