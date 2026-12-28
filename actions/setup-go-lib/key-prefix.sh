#!/usr/bin/env bash
# The part of setup-go-lib's cache key before the hash of the sums and the lock. It is the restore-key too, so an
# entry with another prefix is never restored. The job that writes the entry and the jobs that read it all run this,
# after the install of system-packages.
#
#   SCOPE, RUNNER_OS_NAME, RUNNER_ARCH_NAME
#   GO_VERSION        go env GOVERSION
#   SYSTEM_PACKAGES   system-packages, whose names packages.sh has checked
#   GITHUB_OUTPUT     where prefix is written
#
# With system-packages on a Linux runner, the prefix holds a hash of the installed versions of the packages named
# there and of every installed -dev package, the image's own among them: Go's build cache does not see a changed
# system header or pkg-config file, and would serve the build made with the old one. The hash stands before Go's
# version, so that no job without system-packages has a prefix that such an entry's key starts with.
# Every other job's prefix is setup-go-lib-v1-<scope>-<system>-<architecture>-<Go's version>- and no more.
set -euo pipefail
sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }

read -r -a pkgs <<<"$(printf '%s' "${SYSTEM_PACKAGES:-}" | tr '\n\t' '  ')"
packages=
if [ "${#pkgs[@]}" -gt 0 ] && [ "$RUNNER_OS_NAME" = Linux ]; then
  names=" "
  for p in "${pkgs[@]}"; do names+="${p%%=*} "; done
  # The status is two letters, wanted and present: i in the second is installed, held packages too.
  # shellcheck disable=SC2016 # the ${...} are dpkg-query's own
  installed=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package} ${Architecture} ${Version}\n' |
    awk -v names="$names" '$1 ~ /^.i/ && (index(names, " " $2 " ") || $2 ~ /-dev$/) { print $2, $3, $4 }' | LC_ALL=C sort)
  if [ -z "$installed" ]; then
    echo "::error title=setup-go-lib::dpkg lists none of system-packages and no -dev package as installed, so the cache key can't hold their versions"
    exit 1
  fi
  hash=$(printf '%s\n' "$installed" | sha256 | cut -c1-16)
  echo "::group::setup-go-lib: the cache key holds the versions of $(printf '%s\n' "$installed" | wc -l | tr -d ' ') installed packages, hash $hash"
  printf '%s\n' "$installed"
  echo "::endgroup::"
  packages="pkgs-$hash-"
fi
echo "prefix=setup-go-lib-v1-$SCOPE-$RUNNER_OS_NAME-$RUNNER_ARCH_NAME-$packages$GO_VERSION-" >>"$GITHUB_OUTPUT"
