# shellcheck shell=bash disable=SC2016,SC2154
# The start-* cases' shared parts: release-start.sh over an engine-path whose "programs" are bash scripts,
# with file and otool stubbed, so a case runs on Linux and macOS alike. tests/cases.sh does not run this
# file as a case.

# program puts an executable in engine-path that file calls a Mach-O one.
program() { # $1 name, $2... its lines after the shebang
  put ".tools/engine/$1" '#!/bin/bash' '# mach-o' "${@:2}"
  chmod +x "$work/.tools/engine/$1"
}
# start_check runs release-start.sh. otool gives a program one architecture, or two when it says
# "# universal", each with an LC_UUID but the last of one that says "# no-uuid".
start_check() { # $@ NAME=value
  stub_cmd file 'if grep -q "^# mach-o" "$2"; then echo "Mach-O 64-bit executable arm64"; else echo "ASCII text"; fi'
  stub_cmd otool '[ "$1 $2 $3" = "-arch all -l" ] || exit 1
archs=1; ! grep -q "^# universal" "$4" || archs=2
for ((i = 1; i <= archs; i++)); do
  printf "Load command 0\n      cmd LC_SEGMENT_64\n"
  [ "$i" = "$archs" ] && grep -q "^# no-uuid" "$4" || printf "Load command 1\n     cmd LC_UUID\n"
done'
  run go-lib/release-start.sh TARGET=darwin_arm64 RUNNER_ARCH=ARM64 ENGINE_PATH=.tools/engine START_SECONDS=20 "$@"
}
