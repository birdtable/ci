#!/usr/bin/env bash
# The system packages a build needs, for setup-go-lib's system-packages input: a Wails app's GTK and
# WebKit headers, say. Env: SYSTEM_PACKAGES (Debian package names, each with an optional =version,
# separated by spaces or new lines), RUNNER_OS_NAME, and the optional APT (apt-get) and SUDO (sudo).
# Empty does nothing. On a Linux runner each is installed with apt-get, after one update, with no
# recommended extras; on any other runner nothing is installed, and the log says so. The list is the
# caller's, pinned in its own workflow: setup-go-lib names no package of its own.
set -euo pipefail
apt=${APT:-apt-get}
sudo=${SUDO-sudo}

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

echo "setup-go-lib: installing ${pkgs[*]}"
apt update -q || {
  echo "::error title=setup-go-lib::system-packages: apt-get update failed"
  exit 1
}
apt install -y -q --no-install-recommends -- "${pkgs[@]}" || {
  echo "::error title=setup-go-lib::system-packages: apt-get install of ${pkgs[*]} failed"
  exit 1
}
echo "setup-go-lib: system packages installed"
