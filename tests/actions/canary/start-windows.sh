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
#   home     prints its USERPROFILE, TEMP and TMP, counts what is in it, and leaves a junction there to a folder of
#            this case: the profile is one empty folder, not below RUNNER_TEMP, gone afterwards, and the junction's
#            target stays. A copy of the script that removes through a link loses it
#
# The profile folder's check runs over copies of the script that put the folder elsewhere: below RUNNER_TEMP, and
# below folders of this case whose rights or whose kind each refusal and each exception of the rule needs.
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
echo "the profile folder"
# copy puts a copy of go-lib below work/$1, with the one line $2 of the .ps1 replaced by $3, and sets copied to its
# script.
copy() {
  rm -rf "${work:?}/$1"
  mkdir -p "$work/$1"
  cp -R go-lib "$work/$1/go-lib"
  [ "$(grep -cxF -- "$2" go-lib/release-start-windows.ps1)" = 1 ] || no "release-start-windows.ps1 does not hold the one line '$2'"
  from=$2 to=$3 awk '$0 == ENVIRON["from"] { $0 = ENVIRON["to"] } { print }' go-lib/release-start-windows.ps1 >"$work/$1/go-lib/release-start-windows.ps1"
  grep -qxF -- "$3" "$work/$1/go-lib/release-start-windows.ps1" || no "the copy $1 lacks '$3'"
  copied=$work/$1/go-lib/release-start-windows.sh
}
base='$base = Join-Path $local '\''Temp'\'
kept=$(cygpath -w "$work/kept")
mkdir -p "$work/kept"
echo kept >"$work/kept/file"
mkdir -p "$work/home"
cat >"$work/home/home.cpp" <<CPP
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <string>
int main() {
  for (const char *n : {"USERPROFILE", "TEMP", "TMP"}) printf("%s=%s\n", n, getenv(n));
  std::string home = getenv("USERPROFILE");
  WIN32_FIND_DATAA f;
  HANDLE h = FindFirstFileA((home + "\\\\*").c_str(), &f);
  int held = -2; // "." and ".."
  if (h != INVALID_HANDLE_VALUE) do held++; while (FindNextFileA(h, &f));
  printf("holds %d\n", held);
  fflush(stdout);
  system(("mklink /J \"" + home + "\\\\out\" \"" + R"($kept)" + "\" >nul").c_str());
  printf("linked %d\n", (int)(GetFileAttributesA((home + "\\\\out\\\\file").c_str()) != INVALID_FILE_ATTRIBUTES));
}
CPP
g++ -O1 -static -o "$work/home/home.exe" "$work/home/home.cpp"
rm "$work/home/home.cpp"
starts "$script" "$work/home"
want 0 'home.exe starts'
want 0 '  | holds 0'
want 0 '  | linked 1'
home=$(sed -n 's/^  | USERPROFILE=//p' <<<"$said")
[ -n "$home" ] || no "the program printed no USERPROFILE"
want 0 "  | TEMP=$home"
want 0 "  | TMP=$home"
want 0 "  profile: $home"
[[ ${home,,} != "${RUNNER_TEMP,,}"* ]] || no "the profile '$home' is below RUNNER_TEMP"
[[ ${home,,} != "${USERPROFILE,,}" ]] || no "the profile is the account's own"
[[ $home != *'~'* ]] || no "the profile '$home' is a short name"
[ ! -e "$(cygpath -u "$home")" ] || no "the profile '$home' is still there"
[ -f "$work/kept/file" ] || no "the removal followed the program's junction"

echo "a removal that follows links, in a copy of the script"
copy follows '    if (dir != null && !link) foreach (FileSystemInfo inner in dir.GetFileSystemInfos()) Remove(inner);' \
  '    if (dir != null) foreach (FileSystemInfo inner in dir.GetFileSystemInfos()) Remove(inner);'
starts "$copied" "$work/home"
[ ! -f "$work/kept/file" ] || no "the control: a removal that follows links keeps the junction's target, so the case above proves nothing"

# refused runs the copy over the program that prints its arguments, which must not have run.
refused() { # $1 a text said must hold
  starts "$copied" "$work/says"
  want 1 'says.exe was not started: its profile folder is not safe from other accounts: '
  want 1 "$1"
  ! grep -q '^  | arg ' <<<"$said" || no "the program ran"
}

echo "the profile back below RUNNER_TEMP"
copy runner "$base" '$base = $env:RUNNER_TEMP'
refused "from other accounts: ${RUNNER_TEMP:0:3}"

# A folder of the case's own, below the account's temporary folder, which is safe all the way down.
ours=$(powershell.exe -NoProfile -Command "[Environment]::GetFolderPath('LocalApplicationData')" | tr -d '\r')
ours="$ours\\Temp\\start-windows-case.$$"
# folder makes the folder $1 of the case and a copy of the script whose profile is made below it.
folder() {
  made="$ours\\$1"
  mkdir -p "$(cygpath -u "$made")"
  copy "$1" "$base" "\$base = '$made'"
}
rights() { MSYS2_ARG_CONV_EXCL='*' icacls.exe "$@" >/dev/null || no "icacls $* failed"; }
# stored sets the list of the folder $1 to the SDDL $2, for what icacls cannot write.
cat >"$work/stored.ps1" <<'PS'
param([string]$At, [string]$Sddl)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace Case -Name Sd -MemberDefinition @'
[DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern bool SetFileSecurityW(string name, uint what, byte[] descriptor);
'@
$sd = New-Object Security.AccessControl.RawSecurityDescriptor -ArgumentList $Sddl
$b = New-Object byte[] $sd.BinaryLength
$sd.GetBinaryForm($b, 0)
if (-not [Case.Sd]::SetFileSecurityW($At, 4, $b)) { throw 'SetFileSecurityW failed' }
PS
stored() {
  powershell.exe -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "$(cygpath -w "$work/stored.ps1")" \
    -At "$1" -Sddl "$2" || no "the list $2 was not set on $1"
}

folder open
rights "$made" /grant '*S-1-5-11:(M)'
refused "$made lets S-1-5-11 change it, with the rights 0x1301bf"

folder adds
rights "$made" /grant '*S-1-5-11:(AD)'
starts "$copied" "$work/says"
want 0 'says.exe starts'

folder inherited
rights "$made" /grant '*S-1-5-11:(OI)(CI)(IO)(M)'
refused "lets S-1-5-11 change it, with the rights 0x1301bf"
grep -qF -- "$made\\release-start." <<<"$said" || no "an inherit-only entry is not judged on the profile folder itself"

folder owned
rights "$made" /setowner '*S-1-5-20'
refused "$made has the owner S-1-5-20"

folder nolist
stored "$made" 'D:NO_ACCESS_CONTROL'
refused "$made has no access list"

folder callback
stored "$made" 'D:(A;OICI;FA;;;BA)(XA;;FR;;;WD;(Member_of {SID(BA)}))'
refused "$made has an access entry of type 9"

# No list can keep this job from reading: an entry that denies it does not stop the read here. So a copy of the script
# asks for the audit list too, which its handle may not read.
copy unread '      GetKernelObjectSecurity(h, 5, null, 0, out needed);' '      GetKernelObjectSecurity(h, 13, null, 0, out needed);'
refused 'C:\ cannot be read: '

folder target
rm -rf "$(cygpath -u "$ours\\junction")"
MSYS2_ARG_CONV_EXCL='*' cmd.exe /c mklink /J "$ours\\junction" "$made" >/dev/null || no "no junction was made"
made="$ours\\junction"
copy junction "$base" "\$base = '$made'"
refused "$made is a link or a junction"

[ "$faults" = 0 ] || { echo "engine-windows: $faults faults"; exit 1; }
echo "engine-windows: each program is judged as it must be"
