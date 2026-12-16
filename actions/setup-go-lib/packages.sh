#!/usr/bin/env bash
# The system packages a build needs, for setup-go-lib's system-packages input: a Wails app's GTK and
# WebKit headers, say. Env: SYSTEM_PACKAGES (Debian package names, each with an optional =version,
# separated by spaces or new lines), RUNNER_OS_NAME, and the optional APT (apt-get), SUDO (sudo) and
# APT_ETC (/etc/apt). Empty does nothing. On a Linux runner each is installed with apt-get, after one
# update, with no recommended extras, from the system's own apt sources alone; on any other runner
# nothing is installed, and the log says so. The list is the caller's, pinned in its own workflow:
# setup-go-lib names no package of its own, and adds no apt source.
set -euo pipefail
apt=${APT:-apt-get}
sudo=${SUDO-sudo}
etc=${APT_ETC:-/etc/apt}

read -r -a pkgs <<<"$(printf '%s' "${SYSTEM_PACKAGES:-}" | tr '\n\t' '  ')"
[ "${#pkgs[@]}" -gt 0 ] || exit 0

# A Debian package name, and a version after = when one is pinned: nothing that apt-get reads as an
# option, a path, a pattern or a release.
for p in "${pkgs[@]}"; do
  # A name or version never ends in -: apt-get install reads name- as "remove name". A trailing + (g++) is a
  # real name, and apt reads it as install in any case.
  [[ $p =~ ^[a-z0-9][a-z0-9+.-]*[a-z0-9+.](=[A-Za-z0-9]([A-Za-z0-9.+~:-]*[A-Za-z0-9.+~:])?)?$ ]] || {
    echo "::error title=setup-go-lib::system-packages holds '$p', which is not a Debian package name, with =version or without"
    exit 1
  }
done

if [ "${RUNNER_OS_NAME:-}" != Linux ]; then
  echo "setup-go-lib: system-packages are for Linux runners, and this one is ${RUNNER_OS_NAME:-unnamed}: none installed"
  exit 0
fi

# Through sudo on a hosted runner; SUDO empty runs apt-get as it is (a test, or a runner already root).
apt() {
  if [ -n "$sudo" ]; then
    "$sudo" env DEBIAN_FRONTEND=noninteractive "$apt" "$@"
  else
    env DEBIAN_FRONTEND=noninteractive "$apt" "$@"
  fi
}

# The system's own apt sources: sources.list, and the distribution's deb822 file in sources.list.d
# (ubuntu.sources from Ubuntu 24.04, debian.sources from Debian 12). Every other list there, such as
# the packages.microsoft.com one a hosted runner comes with, is left out of the update and the install:
# its outage cannot fail this step, and no package comes from it. The update keeps the lists it did
# not fetch, so a later step that reads them finds them as they were.
parts=$(mktemp -d)
trap 'rm -rf "$parts"' EXIT
kept=()
if [ -f "$etc/sources.list" ] && grep -q -E '^[[:space:]]*deb(-src)?[[:space:]]' "$etc/sources.list"; then
  kept+=(sources.list)
fi
for f in ubuntu.sources debian.sources; do
  [ -f "$etc/sources.list.d/$f" ] || continue
  cp "$etc/sources.list.d/$f" "$parts/$f"
  kept+=("sources.list.d/$f")
done
[ "${#kept[@]}" -gt 0 ] || {
  echo "::error title=setup-go-lib::system-packages: $etc has no system apt source (a deb line in sources.list, or sources.list.d/ubuntu.sources or debian.sources)"
  exit 1
}
sources=(-o "Dir::Etc::sourcelist=$etc/sources.list" -o "Dir::Etc::sourceparts=$parts")

echo "setup-go-lib: installing ${pkgs[*]}, from ${kept[*]} alone"
apt "${sources[@]}" -o APT::Get::List-Cleanup=false update -q || {
  echo "::error title=setup-go-lib::system-packages: apt-get update failed"
  exit 1
}
apt "${sources[@]}" install -y -q --no-install-recommends -- "${pkgs[@]}" || {
  echo "::error title=setup-go-lib::system-packages: apt-get install of ${pkgs[*]} failed"
  exit 1
}
echo "setup-go-lib: system packages installed"
