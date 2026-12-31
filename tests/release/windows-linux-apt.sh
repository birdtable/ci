# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh: with system-packages set, a windows_amd64 row installs nothing by apt, and says so.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  container SYSTEM_PACKAGES=jq
  want_exit 0
  want_says "windows_amd64 takes no system-packages: nothing is installed by apt"
  want_says "dpkg -i "
  want_not_says "apt-get"
  want_not_says "setup-go-lib: "
}
break_file=go-lib/release-container.sh
break_from='  dpkg -i "$MINGW_DEBS"'
break_to='  SUDO= RUNNER_OS_NAME=Linux bash "$BIRDTABLE_CI/actions/setup-go-lib/packages.sh"; dpkg -i "$MINGW_DEBS"'
