# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib's shared tools' key: the system, the architecture and one hash over tools-lock and the key files
# a caller names (shared-tools-key-files). A change to the lock or to a named file is a new key, so the nightly
# writes a new entry and a pull request misses the old one; a file that is not named, a name listed twice or in
# another order, is the same key. A name that is not a plain file inside the working folder is red.
break_file=actions/setup-go-lib/shared-key.sh
break_from='files=$(printf '"'"'%s\n'"'"' "$LOCK" ${KEY_FILES:-} | LC_ALL=C sort -u)'
break_to='files=$(printf '"'"'%s\n'"'"' "$LOCK")'
key() { # $1 the key files
  run actions/setup-go-lib/shared-key.sh DIR=. FOLDER=.tools/bin LOCK=tools.lock "KEY_FILES=$1" \
    RUNNER_OS_NAME=Linux RUNNER_ARCH_NAME=X64
}
check() {
  local base
  put tools.lock "task linux amd64 aaaa https://example.com/task"
  put tools.yaml "pin 1"
  mkdir -p "$work/tools"
  put tools/go.sum "sum 1"
  put other.txt "not named"
  key "tools.yaml tools/go.sum"
  want_exit 0
  want_out path ./.tools/bin
  base=$(got key)
  [[ $base =~ ^setup-go-lib-tools-v1-Linux-X64-[0-9a-f]{40}$ ]] || fail "key: want the system, the architecture and 40 hex, got '$base'"
  key "tools/go.sum
tools.yaml
tools.yaml"
  want_out key "$base"
  put other.txt "edited, but not named"
  key "tools.yaml tools/go.sum"
  want_out key "$base"
  put tools.yaml "pin 2"
  key "tools.yaml tools/go.sum"
  [ "$(got key)" != "$base" ] || fail "a change to a named key file kept the key"
  put tools.yaml "pin 1"
  put tools/go.sum "sum 2"
  key "tools.yaml tools/go.sum"
  [ "$(got key)" != "$base" ] || fail "a change to a second named key file kept the key"
  put tools/go.sum "sum 1"
  put tools.lock "task linux amd64 bbbb https://example.com/task"
  key "tools.yaml tools/go.sum"
  [ "$(got key)" != "$base" ] || fail "a change to the lock kept the key"
  put tools.lock "task linux amd64 aaaa https://example.com/task"
  key ""
  [ "$(got key)" != "$base" ] || fail "no key files gave the key of two"
  key "tools.yaml"
  [ "$(got key)" != "$base" ] || fail "one key file gave the key of two"
  key "nowhere.txt"
  want_exit 1
  want_says "which is not a file of working-directory"
  key "../tools.yaml"
  want_exit 1
  want_says "not a plain path"
  key "tools/*.sum"
  want_exit 1
  want_says "not a plain path"
  key "/etc/passwd"
  want_exit 1
  want_says "not a plain path"
  run actions/setup-go-lib/shared-key.sh DIR=. FOLDER=../out LOCK=tools.lock KEY_FILES= RUNNER_OS_NAME=Linux RUNNER_ARCH_NAME=X64
  want_exit 1
  want_says "is not a folder inside working-directory"
}
