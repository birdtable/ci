#!/usr/bin/env bash
# Lets a test make an unprivileged user namespace on a GitHub-hosted Ubuntu runner, before the caller's
# tests run. Ubuntu 24.04's AppArmor refuses one by default (kernel.apparmor_restrict_unprivileged_userns=1),
# so go-testkit's NoNetwork, which clones a test into new user and network namespaces, cannot run there.
# Its page: docs/go-lib.md, "User namespaces on Ubuntu".
#
# It changes the setting only on a runner GitHub made for this job and throws away after it: RUNNER_OS
# Linux, RUNNER_ENVIRONMENT github-hosted, and the job's runs-on label one of GitHub's standard Ubuntu
# labels below. On any other runner (self-hosted, or a custom runner input, even one GitHub hosts) it
# changes nothing and says so, since there the setting may be a real machine's.
#
# In: RUNNER_OS, RUNNER_ENVIRONMENT, LABEL (the job's runs-on label). Out: a line saying what it did;
# exit 1 when the sysctl fails, the setting does not read back 0, or a user and network namespace still
# cannot be made. A failure is red, never a skip: a test that needs the namespace would be red after it.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

key=kernel.apparmor_restrict_unprivileged_userns
# GitHub's standard Ubuntu labels whose image has the setting. Not ubuntu-22.04: its kernel has no such key.
labels=(ubuntu-latest ubuntu-24.04 ubuntu-24.04-arm)

if [ "${RUNNER_OS:-}" != Linux ]; then
  echo "go-lib: user namespaces: not Linux (${RUNNER_OS:-unset}): nothing to change"
  exit 0
fi
if [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then
  echo "go-lib: user namespaces: the runner is ${RUNNER_ENVIRONMENT:-unset}, not github-hosted: $key is left as the host has it"
  exit 0
fi
standard=
for l in "${labels[@]}"; do
  [ "${LABEL:-}" = "$l" ] && standard=1
done
if [ -z "$standard" ]; then
  echo "go-lib: user namespaces: runs-on '${LABEL:-}' is not one of GitHub's standard Ubuntu labels (${labels[*]}): $key is left as the image has it"
  exit 0
fi

sudo -n sysctl -w "$key=0" || red "user namespaces: sudo sysctl -w $key=0 failed on $LABEL"
got=$(sysctl -n "$key") || red "user namespaces: sysctl -n $key failed on $LABEL"
[ "$got" = 0 ] || red "user namespaces: $key reads '$got' after it was set to 0 on $LABEL"
unshare --user --net true || red "user namespaces: unshare --user --net still fails on $LABEL with $key=0"
echo "go-lib: user namespaces: $key=0 on $LABEL, a GitHub-hosted runner, and an unprivileged user and network namespace can be made"
