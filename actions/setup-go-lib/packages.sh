#!/usr/bin/env bash
# The system packages a build needs, for setup-go-lib's system-packages input: a Wails app's GTK and
# WebKit headers, say. Env: SYSTEM_PACKAGES (Debian package names, each with an optional =version,
# separated by spaces or new lines), RUNNER_OS_NAME, and the optional APT (apt-get), SUDO (sudo), APT_ETC
# (/etc/apt), and for tests APT_TRY_SECONDS (100) and APT_KILL_SECONDS (10). Empty does nothing. On a
# Linux runner each is installed with apt-get, after one update, with no recommended extras, from the
# system's own apt sources alone; on any other runner nothing is installed, and the log says so. The list
# is the caller's, pinned in its own workflow: setup-go-lib names no package of its own, and adds no apt
# source.
#
# The update and the install are one try, on one clock, and a try the clock cuts is followed by a second
# (go-lib/apt-tries.sh). One that fails by itself is red at once: a second would fail the same way.
#
# The worst case: first try 110 s (100 and 10 to kill it), dpkg 49, second try 110: 269 s, and up to 3 more,
# since the clock counts whole seconds. That is inside the 5 minutes a test job has beside its test time
# (job_minutes, go-lib/lib.sh). A good install of a small package takes about 20 s. On a slow mirror one took
# about 255 s and was green: a try is now cut well before that, and the second goes
# to another mirror where there is one.
set -euo pipefail
apt=${APT:-apt-get}
sudo=${SUDO-sudo}
etc=${APT_ETC:-/etc/apt}
limit=${APT_TRY_SECONDS:-100}
kill_after=${APT_KILL_SECONDS:-10}
name=setup-go-lib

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

# Through sudo on a hosted runner; SUDO empty runs apt-get as it is (a test, or a container already root).
root=()
[ -z "$sudo" ] || root=("$sudo")
# shellcheck source=go-lib/apt-tries.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../go-lib/apt-tries.sh"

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

# try <number>: the update, then the install in the seconds it left. Sets status and cut, as clocked does,
# and what, the call that ended the try.
try() {
  local start=$SECONDS left
  echo "setup-go-lib: try $1: cut after $limit s"
  what='apt-get update'
  clocked "$limit" env DEBIAN_FRONTEND=noninteractive "$apt" "${sources[@]}" -o APT::Get::List-Cleanup=false update -q
  if [ "$status" = 0 ]; then
    what="apt-get install of ${pkgs[*]}"
    left=$((limit - (SECONDS - start)))
    # timeout reads 0 as no limit.
    [ "$left" -gt 0 ] || left=1
    clocked "$left" env DEBIAN_FRONTEND=noninteractive "$apt" "${sources[@]}" install -y -q --no-install-recommends -- "${pkgs[@]}"
  fi
  echo "setup-go-lib: try $1: exit $status after $((SECONDS - start)) s"
}

try 1
if [ "$cut" = 1 ]; then
  mend_dpkg
  second_mirror
  try 2
fi
if [ "$cut" = 1 ]; then
  echo "::error title=setup-go-lib::system-packages: the package mirrors were too slow: the clock cut both tries, each after $limit s"
  exit 1
fi
[ "$status" = 0 ] || {
  echo "::error title=setup-go-lib::system-packages: $what failed"
  exit 1
}
echo "setup-go-lib: system packages installed"
