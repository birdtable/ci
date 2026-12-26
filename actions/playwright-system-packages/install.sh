#!/usr/bin/env bash
# The system packages of Playwright's browsers, installed by the caller's own Playwright (npx --no-install
# playwright install-deps), after npm ci. Used by the action beside it and by content/js-leg.sh.
#
# A slow package mirror gives apt no error to move on from, so each of two tries is cut by the clock. After
# a cut, dpkg --configure -a mends what was left half set up, and the second try runs; on a GitHub-hosted
# runner whose apt sources use the image's mirror list, from Ubuntu's main mirror over https. The clock, the
# mend and the mirror are go-lib/apt-tries.sh's, which setup-go-lib's packages.sh shares.
#
# The worst case with the default of 150 s a try, and js-leg.sh's browser download after it:
#   first try 160 (150 and 10 to kill it), dpkg 49 (9 for its lock, 30 and 10 for the last call),
#   second try 160, browser 130 (120 and 10): 499 s, inside a 10 minute job.
#
# In (environment): DIR (a path from the working directory, default .), BROWSERS (names separated by
# spaces), TRY_SECONDS (default 150), and for tests PW_APT_ETC (/etc/apt) and PW_KILL_SECONDS (10).
# Linux alone: elsewhere Playwright installs no system packages.
set -euo pipefail

name=playwright-system-packages
red() {
  echo "::error title=$name::$1"
  exit "${2:-1}"
}

# Read before the cd below: the path may be a relative one.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dir=${DIR:-.}
limit=${TRY_SECONDS:-150}
kill_after=${PW_KILL_SECONDS:-10}
etc=${PW_APT_ETC:-/etc/apt}
read -r -a browsers <<<"$(tr '\n' ' ' <<<"${BROWSERS:-}")"

# Every input is checked before anything runs as root.
[ "${#browsers[@]}" -gt 0 ] || red "browsers is empty"
for b in "${browsers[@]}"; do
  [[ $b =~ ^[A-Za-z0-9][A-Za-z0-9-]*$ ]] || red "browsers holds a name that is not letters, digits and dashes"
done
[[ $limit =~ ^[1-9][0-9]{0,2}$ ]] || red "try-seconds is not a whole number of seconds from 1 to 999"
case "/$dir/" in
//* | */../*) red "directory is not a path inside the working directory" ;;
esac
[[ $dir != -* ]] && [ -d "$dir" ] || red "directory is not a directory"
cd "$dir"

if [ "$(uname -s)" != Linux ]; then
  echo "$name: not Linux: no system packages to install"
  exit 0
fi

root=()
[ "$(id -u)" = 0 ] || root=(sudo)
# shellcheck source=go-lib/apt-tries.sh
. "$here/../../go-lib/apt-tries.sh"

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

# attempt <try>: one install-deps under the clock. Sets status and cut, as clocked does.
# Its output goes to a file of its own and is shown when it ends: a pipe would be waited for until the last
# process holding it ends, and one that outlives the cut would hold the try past its clock.
attempt() {
  local start=$SECONDS hosts log=$logs/$1
  echo "$name: try $1: cut after $limit s"
  clocked "$limit" env "PATH=$PATH" npm_config_logs_max=0 npm_config_update_notifier=false \
    npx --no-install playwright install-deps "${browsers[@]}" >"$log" 2>&1
  cat "$log"
  # The hosts apt fetched from, by its own "Get:" lines.
  hosts=$(awk '/^Get:[0-9]+ https?:\/\// { split($2, p, "/"); print p[3] }' "$log" | sort -u | tr '\n' ' ')
  echo "$name: try $1: served by: ${hosts:-none }exit $status after $((SECONDS - start)) s"
}

attempt 1
[ "$status" != 0 ] || exit 0
[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"

mend_dpkg
second_mirror
attempt 2
[ "$status" != 0 ] || exit 0
[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"
red "the package mirrors did not deliver the browsers' system packages: the last try was cut after $limit s"
