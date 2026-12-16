#!/usr/bin/env bash
# The canary's apt-sources job: setup-go-lib's packages.sh with real apt, on a hosted runner (through
# sudo) or in go-release's default engine-image (as root, SUDO empty). An unreachable source is planted
# in sources.list.d first, and a plain apt-get update is red with it, as a runner's packages.microsoft.com
# list was when it answered 403. Then packages.sh installs a package all the same, a package that does
# not exist is still red, and the planted list is still there. Env: SUDO (sudo, or empty), and CI, the
# root of this repository's checkout.
set -euo pipefail
sudo=${SUDO-sudo}
as_root() { if [ -n "$sudo" ]; then "$sudo" "$@"; else "$@"; fi; }
packages=$CI/actions/setup-go-lib/packages.sh
red() { echo "::error title=canary::apt-sources: $*"; exit 1; }

# shellcheck source=/dev/null
. /etc/os-release
planted=/etc/apt/sources.list.d/canary-unreachable.list
echo "deb http://127.0.0.1:9/ubuntu ${VERSION_CODENAME:?} main" | as_root tee "$planted" >/dev/null
echo "apt-sources: planted $(cat "$planted")"

if as_root env DEBIAN_FRONTEND=noninteractive apt-get update -q; then
  red "a plain apt-get update is green with the unreachable source planted, so this job proves nothing"
fi
echo "apt-sources: a plain apt-get update is red with it, as it should be"

pkg=hello
! dpkg -s "$pkg" >/dev/null 2>&1 || red "$pkg is installed before packages.sh runs, so this job proves nothing"
SYSTEM_PACKAGES=$pkg RUNNER_OS_NAME=Linux SUDO=$sudo bash "$packages" || red "packages.sh is red with an unreachable source planted"
dpkg -s "$pkg" >/dev/null 2>&1 || red "packages.sh was green but $pkg is not installed"
echo "apt-sources: $pkg installed with the unreachable source planted"

missing=canary-no-such-package
log=$(mktemp)
if SYSTEM_PACKAGES=$missing RUNNER_OS_NAME=Linux SUDO=$sudo bash "$packages" >"$log" 2>&1; then
  cat "$log"
  red "packages.sh is green on $missing, a package that does not exist"
fi
cat "$log"
grep -qF "apt-get install of $missing failed" "$log" || red "packages.sh was red on $missing, but not at its install"
echo "apt-sources: $missing is red at its install"

[ -f "$planted" ] || red "packages.sh removed $planted"
as_root rm -f "$planted"
echo "apt-sources: green"
