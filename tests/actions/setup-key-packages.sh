# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's cache key with system-packages, on Linux: its prefix, which is the restore-key too, holds a hash
# of the installed versions of the named packages and of every installed -dev package. Another version of either is
# another prefix; a package that is neither, one that is not installed, or the input in another order is not. No
# job without system-packages has a prefix that this one starts with, nor the other way round. The log names the
# number of packages and the hash.
break_file=actions/setup-go-lib/key-prefix.sh
break_from=' || $2 ~ /-dev$/)'
break_to=')'
prefix() { # $1 system-packages, $2... the packages dpkg knows, one a line: <status> <name> <architecture> <version>
  put dpkg "${@:2}"
  run actions/setup-go-lib/key-prefix.sh SCOPE=unit RUNNER_OS_NAME=Linux RUNNER_ARCH_NAME=X64 GO_VERSION=go1.27.5 \
    "SYSTEM_PACKAGES=$1" "DPKG=$work/dpkg"
}
check() {
  local base gtk='ii  libgtk-3-dev amd64 3.24.41-4ubuntu1.3' zsh='ii  zsh amd64 5.9-6ubuntu2' libc='ii  libc6-dev amd64 2.39-0ubuntu8.6'
  local vim='ii  vim amd64 9.1' gone='rc  libold-dev amd64 1.0'
  stub_cmd dpkg-query '[ "$1" = -W ] || exit 2; cat "$DPKG"'
  prefix 'libgtk-3-dev zsh=5.9-6ubuntu2' "$gtk" "$zsh" "$libc" "$vim" "$gone"
  want_exit 0
  base=$(got prefix)
  [[ $base =~ ^setup-go-lib-v1-unit-Linux-X64-pkgs-([0-9a-f]{16})-go1\.27\.5-$ ]] || fail "want the packages' hash in the prefix, before Go's version, got '$base'"
  want_says "the cache key holds the versions of 3 installed packages, hash ${BASH_REMATCH[1]:-none}"
  want_says 'libc6-dev amd64 2.39-0ubuntu8.6'
  [[ $base != setup-go-lib-v1-unit-Linux-X64-go1.27.5-* ]] || fail "a job without system-packages would restore this entry: '$base'"

  prefix $'zsh\nlibgtk-3-dev' "$libc" "$zsh" "$gtk" "$vim" "$gone"
  want_out prefix "$base"
  prefix 'libgtk-3-dev zsh' "$gtk" "$zsh" "$libc" 'ii  vim amd64 9.2' 'rc  libold-dev amd64 2.0'
  want_out prefix "$base"

  prefix 'libgtk-3-dev zsh' "$gtk" 'ii  zsh amd64 5.9-6ubuntu3' "$libc" "$vim" "$gone"
  [ "$(got prefix)" != "$base" ] || fail "another version of a named package kept the prefix"
  prefix 'libgtk-3-dev zsh' "$gtk" "$zsh" 'ii  libc6-dev amd64 2.39-0ubuntu8.7' "$vim" "$gone"
  [ "$(got prefix)" != "$base" ] || fail "another version of a -dev package that is not named kept the prefix"
  prefix 'libgtk-3-dev zsh' "$gtk" "$zsh" "$libc" "$vim" 'ii  libold-dev amd64 1.0'
  [ "$(got prefix)" != "$base" ] || fail "one more installed -dev package kept the prefix"

  prefix zsh "$vim"
  want_exit 1
  want_says 'dpkg lists none of system-packages and no -dev package as installed'
}
