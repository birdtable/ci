# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's cache key for every job without system-packages, and for one on macOS or Windows with them: byte
# for byte the key it had before packages were in any key, so no caller's cache is cold for a thing it does not
# use. dpkg is not asked.
break_file=actions/setup-go-lib/key-prefix.sh
break_from='&& [ "$RUNNER_OS_NAME" = Linux ]; then'
break_to='&& true; then'
prefix() { # $1 the system, $2 the architecture, $3 system-packages
  run actions/setup-go-lib/key-prefix.sh SCOPE=os-leg "RUNNER_OS_NAME=$1" "RUNNER_ARCH_NAME=$2" GO_VERSION=go1.27.5 \
    "SYSTEM_PACKAGES=$3" "CALLS=$out_dir/calls"
  want_exit 0
  want_out prefix "setup-go-lib-v1-os-leg-$1-$2-go1.27.5-"
}
check() {
  stub_cmd dpkg-query 'echo "$*" >>"$CALLS"; echo "ii  libc6-dev amd64 2.39-0ubuntu8.6"'
  mkdir -p "$out_dir"
  : >"$out_dir/calls"
  prefix Linux X64 ''
  prefix Linux ARM64 $' \n\t'
  prefix macOS ARM64 ''
  prefix macOS ARM64 'libgtk-3-dev zsh'
  prefix Windows X64 libgtk-3-dev
  [ ! -s "$out_dir/calls" ] || fail "want dpkg-query not run, got: $(cat "$out_dir/calls")"
}
