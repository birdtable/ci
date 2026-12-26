# shellcheck shell=bash
# apt by the clock, sourced by actions/setup-go-lib/packages.sh and
# actions/playwright-system-packages/install.sh. A slow package mirror gives apt no error to move on from, so
# each of their two tries is cut by the clock; between the two, dpkg is mended and, where there is one,
# another mirror takes over. apt's signature check is not touched.
#
# The script that sources it sets:
#   name        the log lines' first word
#   root        an array, the command that runs another as root (sudo), or empty for a script that is root
#   kill_after  the seconds from the soft signal to the hard one
#   etc         /etc/apt

# status and cut are read by the scripts that source this file.
# shellcheck disable=SC2034,SC2154

# clocked <seconds> <command> [argument ...]: the command as root, so that the cut reaches apt-get, ended after
# the seconds. Sets status, its exit, and cut to 1 when the clock ended it.
clocked() {
  local seconds=$1 start=$SECONDS
  shift
  status=0
  ${root[@]+"${root[@]}"} timeout --kill-after="$kill_after" "$seconds" "$@" || status=$?
  cut=0
  if { [ "$status" = 124 ] || [ "$status" = 137 ]; } && [ $((SECONDS - start)) -ge "$seconds" ]; then cut=1; fi
}

# mend_dpkg sets up what a cut left half set up. A dpkg that outlives a cut is not killed by force: a package
# half written is worse than a wait. So its lock is waited for. 49 s at most, with kill_after 10: 9 for the
# lock, 30 and 10 for the last call.
mend_dpkg() {
  local start=$SECONDS mended
  while :; do
    mended=0
    ${root[@]+"${root[@]}"} timeout --kill-after="$kill_after" 30 \
      env DEBIAN_FRONTEND=noninteractive dpkg --configure -a || mended=$?
    # Exit 2: dpkg still holds its lock, as it can for a moment after the cut.
    if [ "$mended" != 2 ] || [ $((SECONDS - start)) -ge 9 ]; then break; fi
    sleep 1
  done
  echo "$name: dpkg --configure -a: exit $mended after $((SECONDS - start)) s"
}

# second_mirror sends the second try to Ubuntu's main mirror over https, on a GitHub-hosted runner whose apt
# sources use the image's mirror list. Anywhere else no file is changed.
second_mirror() {
  local list=$etc/apt-mirrors.txt
  if [ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] && [ -f "$list" ] &&
    grep -rqs "mirror+file:$list" "$etc/sources.list" "$etc/sources.list.d"; then
    printf '%s\tpriority:%s\n' https://archive.ubuntu.com/ubuntu/ 1 https://security.ubuntu.com/ubuntu/ 2 |
      ${root[@]+"${root[@]}"} tee "$list" >/dev/null
    echo "$name: the second try goes to archive.ubuntu.com"
  else
    echo "$name: no other mirror for this runner: the second try goes to the same one"
  fi
}
