# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's system-packages (packages.sh) reads the system's own apt sources alone: sources.list
# and sources.list.d/ubuntu.sources or debian.sources. A list a runner comes with beside them
# (packages.microsoft.com's) is in neither the update nor the install, the update keeps the lists it
# did not fetch, and a system with no source of its own is red before apt runs.
break_file=actions/setup-go-lib/packages.sh
break_from='-o "Dir::Etc::sourceparts=$parts")'
break_to='-o "Dir::Etc::sourceparts=$etc/sources.list.d")'
check() {
  # Each call's line, then the source files apt was given: the list, and each file of the parts folder.
  stub_cmd apt-get 'list= parts=
for a in "$@"; do
  case $a in Dir::Etc::sourcelist=*) list=${a#*=} ;; Dir::Etc::sourceparts=*) parts=${a#*=} ;; esac
done
echo "apt-get $*" >>"$APT_LOG"
echo "list $list" >>"$APT_LOG"
for f in "$parts"/*; do [ -e "$f" ] && echo "part $(basename "$f")" >>"$APT_LOG"; done
true'
  local e=$out_dir/etc
  mkdir -p "$e/sources.list.d"
  planted() { echo 'deb [arch=amd64] https://packages.microsoft.com/ubuntu/24.04/prod noble main' >"$e/sources.list.d/microsoft-prod.list"; }

  # Ubuntu 24.04's layout: sources.list holds a comment, ubuntu.sources the archive.
  echo '# Ubuntu sources have moved to /etc/apt/sources.list.d/ubuntu.sources' >"$e/sources.list"
  printf 'Types: deb\nURIs: mirror+file:/etc/apt/apt-mirrors.txt\nSuites: noble noble-updates\nComponents: main universe\n' >"$e/sources.list.d/ubuntu.sources"
  planted
  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=pkgconf RUNNER_OS_NAME=Linux SUDO= "APT_LOG=$out_dir/apt" "APT_ETC=$e"
  want_exit 0
  want_says 'from sources.list.d/ubuntu.sources alone'
  [ "$(grep -c '^part ubuntu.sources$' "$out_dir/apt")" = 2 ] || fail "ubuntu.sources is not in both calls: $(cat "$out_dir/apt")"
  ! grep -q '^part microsoft-prod.list$' "$out_dir/apt" || fail "the planted list reached apt: $(cat "$out_dir/apt")"
  [ "$(grep -c "^list $e/sources.list\$" "$out_dir/apt")" = 2 ] || fail "sources.list is not the list of both calls: $(cat "$out_dir/apt")"
  grep -q '^apt-get .*-o APT::Get::List-Cleanup=false update -q$' "$out_dir/apt" || fail "the update drops the lists it did not fetch: $(cat "$out_dir/apt")"
  grep -q '^apt-get -o Dir::Etc::sourcelist=.* install -y ' "$out_dir/apt" || fail "the install reads every source: $(cat "$out_dir/apt")"

  # Ubuntu 22.04's layout, and the default engine-image's: the archive in sources.list, no .sources.
  rm "$e/sources.list.d/ubuntu.sources"
  echo 'deb http://archive.ubuntu.com/ubuntu/ jammy main restricted' >"$e/sources.list"
  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=pkgconf RUNNER_OS_NAME=Linux SUDO= "APT_LOG=$out_dir/apt" "APT_ETC=$e"
  want_exit 0
  want_says 'from sources.list alone'
  ! grep -q '^part ' "$out_dir/apt" || fail "a list of sources.list.d reached apt: $(cat "$out_dir/apt")"

  # Debian 12's: debian.sources.
  : >"$e/sources.list"
  printf 'Types: deb\nURIs: http://deb.debian.org/debian\nSuites: bookworm\nComponents: main\n' >"$e/sources.list.d/debian.sources"
  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=pkgconf RUNNER_OS_NAME=Linux SUDO= "APT_LOG=$out_dir/apt" "APT_ETC=$e"
  want_exit 0
  want_says 'from sources.list.d/debian.sources alone'
  ! grep -q '^part microsoft-prod.list$' "$out_dir/apt" || fail "the planted list reached apt: $(cat "$out_dir/apt")"

  # No source of the system's own: red, and apt never runs.
  rm "$e/sources.list.d/debian.sources"
  : >"$out_dir/apt"
  run actions/setup-go-lib/packages.sh SYSTEM_PACKAGES=pkgconf RUNNER_OS_NAME=Linux SUDO= "APT_LOG=$out_dir/apt" "APT_ETC=$e"
  want_exit 1
  want_says 'has no system apt source'
  [ ! -s "$out_dir/apt" ] || fail "apt ran with no system source: $(cat "$out_dir/apt")"
}
