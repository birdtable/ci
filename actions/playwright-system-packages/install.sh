#!/usr/bin/env bash
# The system packages of Playwright's browsers, installed by the caller's own Playwright (npx --no-install
# playwright install-deps), after npm ci. Used by the action beside it and by content/js-leg.sh.
#
# A slow package mirror gives apt no error to move on from, so each of two tries is cut by the clock, as
# root so that the cut reaches apt-get. After a cut, dpkg --configure -a mends what was left half set up,
# and the second try runs; on a GitHub-hosted runner whose apt sources use the image's mirror list, from
# Ubuntu's main mirror over https. apt's signature check is not touched.
#
# A dpkg that outlives a cut is not killed by force: a package half written is worse than a wait. The wait
# for its lock and dpkg --configure -a are there for it.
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

logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

# attempt <try>: one install-deps under the clock. Sets status, and cut to 1 when the clock ended it.
# Its output goes to a file of its own and is shown when it ends: a pipe would be waited for until the last
# process holding it ends, and one that outlives the cut would hold the try past its clock.
attempt() {
  local start=$SECONDS took hosts log=$logs/$1
  echo "$name: try $1: cut after $limit s"
  set +e
  ${root[@]+"${root[@]}"} timeout --kill-after="$kill_after" "$limit" \
    env "PATH=$PATH" npm_config_logs_max=0 npm_config_update_notifier=false \
    npx --no-install playwright install-deps "${browsers[@]}" >"$log" 2>&1
  status=$?
  set -e
  cat "$log"
  took=$((SECONDS - start))
  cut=0
  if { [ "$status" = 124 ] || [ "$status" = 137 ]; } && [ "$took" -ge "$limit" ]; then cut=1; fi
  # The hosts apt fetched from, by its own "Get:" lines.
  hosts=$(awk '/^Get:[0-9]+ https?:\/\// { split($2, p, "/"); print p[3] }' "$log" | sort -u | tr '\n' ' ')
  echo "$name: try $1: served by: ${hosts:-none }exit $status after $took s"
}

attempt 1
[ "$status" != 0 ] || exit 0
[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"

start=$SECONDS
while :; do
  mended=0
  ${root[@]+"${root[@]}"} timeout --kill-after="$kill_after" 30 dpkg --configure -a || mended=$?
  # Exit 2: dpkg still holds its lock, as it can for a moment after the cut.
  if [ "$mended" != 2 ] || [ $((SECONDS - start)) -ge 9 ]; then break; fi
  sleep 1
done
echo "$name: dpkg --configure -a: exit $mended after $((SECONDS - start)) s"

list=$etc/apt-mirrors.txt
if [ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] && [ -f "$list" ] &&
  grep -rqs "mirror+file:$list" "$etc/sources.list" "$etc/sources.list.d"; then
  printf '%s\tpriority:%s\n' https://archive.ubuntu.com/ubuntu/ 1 https://security.ubuntu.com/ubuntu/ 2 |
    ${root[@]+"${root[@]}"} tee "$list" >/dev/null
  echo "$name: the second try goes to archive.ubuntu.com"
else
  echo "$name: no other mirror for this runner: the second try goes to the same one"
fi

attempt 2
[ "$status" != 0 ] || exit 0
[ "$cut" = 1 ] || red "playwright install-deps failed with exit $status" "$status"
red "the package mirrors did not deliver the browsers' system packages: the last try was cut after $limit s"
