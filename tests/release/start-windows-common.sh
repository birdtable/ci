# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The programs of the release-start-windows.sh cases, and the run of the script. The suite runs on Linux, so
# PowerShell is a stub that gives the answer a case sets in answer and prints what it was given; the real one runs
# on Windows in canary's job engine-windows, with a program of each kind.
pe() { # $1 a file in work, $2 its characteristics, two bytes as printf writes them
  mkdir -p "$(dirname "$work/$1")"
  {
    printf 'MZ'
    head -c 58 /dev/zero
    printf '\200\000\000\000'
    head -c 64 /dev/zero
    printf 'PE\000\000'
    head -c 18 /dev/zero
    # shellcheck disable=SC2059
    printf "$2"
    head -c 64 /dev/zero
  } >"$work/$1"
}
program='\042\000' # an executable
library='\042\040' # the same, and a DLL
system() { # $1 the bash body of the stub powershell.exe
  local at=$work/System32/WindowsPowerShell/v1.0
  mkdir -p "$at"
  printf '#!/usr/bin/env bash\n%s\n' "$1" >"$at/powershell.exe"
  chmod +x "$at/powershell.exe"
  stub_cmd cygpath 'case $1 in -S) printf "%s\n" "$PWD/System32" ;; -w) printf "%s\n" "$2" ;; esac'
}
start_windows() { # $@ NAME=value
  run go-lib/release-start-windows.sh TARGET=windows_amd64 RUNNER_ARCH=X64 "ENGINE=$work/engine" "$@"
}
