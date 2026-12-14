# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# userns.sh sets kernel.apparmor_restrict_unprivileged_userns to 0 on a GitHub-hosted runner whose label is
# one of GitHub's standard Ubuntu labels, and on no other: not self-hosted, not a custom label GitHub hosts,
# not Windows or macOS. Where it sets it, a failed sysctl, a value that does not read back 0, or an unshare
# that still fails is red.
break_file=go-lib/userns.sh
break_from='if [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then'
break_to='if false; then'
stubs() { # $1 sysctl -w: ok, or fail; $2 the value sysctl -n reads: set (what -w wrote), or a fixed value; $3 unshare: ok or fail
  stub_cmd sudo 'echo "sudo $*" >>calls; [ "$1" = -n ] && shift; exec "$@"'
  stub_cmd sysctl "echo \"sysctl \$*\" >>calls
if [ \"\$1\" = -w ]; then [ $1 = ok ] || exit 1; echo \"\${2#*=}\" >value; echo \"\$2\"; exit 0; fi
if [ $2 = set ]; then cat value; else echo $2; fi"
  stub_cmd unshare "echo \"unshare \$*\" >>calls; [ $3 = ok ]"
  rm -f "$work/calls" "$work/value"
}
hosted=(RUNNER_OS=Linux RUNNER_ENVIRONMENT=github-hosted)
check() {
  local l
  for l in ubuntu-latest ubuntu-24.04 ubuntu-24.04-arm; do
    stubs ok set ok
    run go-lib/userns.sh "${hosted[@]}" "LABEL=$l"
    want_exit 0
    want_says "kernel.apparmor_restrict_unprivileged_userns=0 on $l, a GitHub-hosted runner"
    [ "$(cat "$work/calls")" = "sudo -n sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
sysctl -n kernel.apparmor_restrict_unprivileged_userns
unshare --user --net true" ] || fail "$l: the calls: $(cat "$work/calls")"
  done

  # Red where it sets it and that fails.
  stubs fail set ok
  run go-lib/userns.sh "${hosted[@]}" LABEL=ubuntu-latest
  want_exit 1
  want_says 'user namespaces: sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 failed on ubuntu-latest'
  stubs ok 1 ok
  run go-lib/userns.sh "${hosted[@]}" LABEL=ubuntu-latest
  want_exit 1
  want_says "kernel.apparmor_restrict_unprivileged_userns reads '1' after it was set to 0 on ubuntu-latest"
  stubs ok set fail
  run go-lib/userns.sh "${hosted[@]}" LABEL=ubuntu-24.04
  want_exit 1
  want_says 'unshare --user --net still fails on ubuntu-24.04'

  # Left as it is: self-hosted (even labelled ubuntu-latest), a custom label, an older image, another system.
  stubs fail 1 fail
  run go-lib/userns.sh RUNNER_OS=Linux RUNNER_ENVIRONMENT=self-hosted LABEL=ubuntu-latest
  want_exit 0
  want_says 'the runner is self-hosted, not github-hosted'
  [ ! -e "$work/calls" ] || fail "self-hosted: it called $(cat "$work/calls")"
  run go-lib/userns.sh RUNNER_OS=Linux LABEL=ubuntu-latest
  want_exit 0
  want_says 'the runner is unset, not github-hosted'
  for l in linux-8core-arm64 ubuntu-24.04-16core ubuntu-22.04 '' 'ubuntu-latest '; do
    run go-lib/userns.sh "${hosted[@]}" "LABEL=$l"
    want_exit 0
    want_says "runs-on '$l' is not one of GitHub's standard Ubuntu labels"
  done
  for l in Windows macOS; do
    run go-lib/userns.sh "RUNNER_OS=$l" RUNNER_ENVIRONMENT=github-hosted LABEL=ubuntu-latest
    want_exit 0
    want_says "not Linux ($l)"
  done
  [ ! -e "$work/calls" ] || fail "a runner it leaves: it called $(cat "$work/calls")"
}
