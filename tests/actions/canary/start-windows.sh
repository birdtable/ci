#!/usr/bin/env bash
# canary's engine-windows job: go-lib/release-start-windows.sh, which go-release's job start runs, over programs
# of each kind on Windows itself. $1 is the folder of the static program that was built on Linux. The others are built
# here with the image's own MinGW:
#
#   quits    ends with 53, 0x35, the low 8 bits of 0xC0000135: it starts
#   says     prints what it was given: --version alone, the PATH and the names of the environment, no input
#   lacks    C++ threads, linked without -static: the DLLs of MinGW it asks for are in no folder of Windows. A control
#            starts it under this runner's whole PATH, where they are. The script refuses it, with 0xC0000135; a copy of
#            the script given that whole PATH passes it, so the refusal is the short PATH's doing
#   endless  never ends: it is refused when its seconds are over, and is gone after
#
# Run from the repository's root, in Git Bash.
# shellcheck disable=SC2016 # the PowerShell lines are read as they are
set -euo pipefail
work=$RUNNER_TEMP/start-windows
mkdir -p "$work"
# no names a fault and goes on, so that one run shows them all; the last lines make the job red for any.
faults=0
no() { echo "::error title=canary::engine-windows: $*"; faults=$((faults + 1)); }

# starts runs the script $1 over the folder $2 and keeps what it says in said, and its exit status in status.
starts() {
  status=0
  said=$(TARGET=windows_amd64 ENGINE=$2 START_SECONDS=${3:-30} PLANTED_TOKEN=planted bash "$1" 2>&1) || status=$?
  said=${said//$'\r'/}
  # Not as it is: its ::error is what a refusal says here, and no fault of this job.
  printf '  > %s\n' "${said//$'\n'/$'\n'  > }"
}
want() { # $1 the exit status, $2 a text said must hold
  [ "$status" = "$1" ] || no "exit status $status, not $1"
  grep -qF -- "$2" <<<"$said" || no "it does not say '$2'"
}
built() { # $1 the program, $2... flags; its source is on stdin
  mkdir -p "$work/$1"
  g++ -x c++ -O1 -o "$work/$1/$1.exe" "${@:2}" -
}
script=$PWD/go-lib/release-start-windows.sh

echo "the program built on Linux"
starts "$script" "$(cd "$1" && pwd)"
want 0 '  | windows-fixture: 4 threads counted 40000'
want 0 'threads.exe starts (--version: exit code 0x00000000)'

echo "a program with an exit code of its own"
built quits -static <<'CPP'
int main() { return 53; }
CPP
starts "$script" "$work/quits"
want 0 'quits.exe starts (--version: exit code 0x00000035)'

echo "what a program is given"
built says -static <<'CPP'
#include <cstdio>
#include <cstdlib>
#include <cstring>
int main(int argc, char **argv, char **env) {
  for (int i = 1; i < argc; i++) printf("arg %s\n", argv[i]);
  for (char **e = env; *e; e++) printf("name %.*s\n", (int)strcspn(*e, "="), *e);
  printf("PATH %s\ninput %d\n", getenv("PATH"), getchar());
}
CPP
starts "$script" "$work/says"
want 0 'says.exe starts'
want 0 '  | input -1'
[ "$(grep -c '^  | arg ' <<<"$said")" = 1 ] || no "it was given more than one argument"
want 0 '  | arg --version'
names=$(sed -n 's/^  | name //p' <<<"$said" | tr '[:lower:]' '[:upper:]' | LC_ALL=C sort | tr '\n' ' ')
[ "$names" = "PATH SYSTEMROOT TEMP TMP USERPROFILE " ] || no "its environment holds: $names"
root=$(cygpath -w "$SYSTEMROOT")
path=$(sed -n 's/^  | PATH //p' <<<"$said")
[ "${path,,}" = "${root,,}\\system32;${root,,}" ] || no "its PATH is '$path'"

echo "a program that lacks a DLL"
built lacks <<'CPP'
#include <mutex>
#include <string>
#include <thread>
#include <cstdio>
int main() {
  std::mutex m;
  std::string s;
  std::thread t([&] { std::lock_guard<std::mutex> hold(m); s += std::to_string(1); });
  t.join();
  puts(s.c_str());
}
CPP
asks=$(objdump -p "$work/lacks/lacks.exe" | tr -d '\r' | sed -n 's/^[[:space:]]*DLL Name: //p')
echo "it asks for: ${asks//$'\n'/ }"
grep -qxE 'libstdc\+\+-6\.dll|libgcc_s_seh-1\.dll|libwinpthread-1\.dll' <<<"$asks" || no "lacks.exe asks for no DLL of MinGW's, so it proves nothing"
out=$("$work/lacks/lacks.exe") || no "the control: lacks.exe does not start under the runner's whole PATH, so its refusal proves nothing"
[ "${out%$'\r'}" = 1 ] || no "the control: lacks.exe says '$out'"
starts "$script" "$work/lacks"
want 1 'lacks.exe does not start: run with --version, it ended with the Windows error code 0xC0000135: a DLL it needs is not there'

echo "the same under the runner's whole PATH, put back in a copy of the script"
cp -R go-lib "$work/go-lib"
short='$path = "$system;$windows"'
[ "$(grep -cxF -- "$short" go-lib/release-start-windows.ps1)" = 1 ] || no "release-start-windows.ps1 does not set its PATH on the one line '$short'"
awk -v short="$short" '$0 == short { $0 = "$path = $env:PATH" } { print }' go-lib/release-start-windows.ps1 >"$work/go-lib/release-start-windows.ps1"
grep -qxF '$path = $env:PATH' "$work/go-lib/release-start-windows.ps1" || no "the copy still has the short PATH"
starts "$work/go-lib/release-start-windows.sh" "$work/lacks"
want 0 'lacks.exe starts (--version: exit code 0x00000000)'

echo "a program that never ends"
built endless -static <<'CPP'
#include <windows.h>
int main() { for (;;) Sleep(1000); }
CPP
starts "$script" "$work/endless" 5
want 1 'endless.exe does not start: run with --version, it was still running after 5s'
left=$(MSYS2_ARG_CONV_EXCL='*' tasklist.exe /FI 'IMAGENAME eq endless.exe')
! grep -qi 'endless\.exe' <<<"$left" || no "endless.exe still runs: $left"
[ "$faults" = 0 ] || { echo "engine-windows: $faults faults"; exit 1; }
echo "engine-windows: each program is judged as it must be"
