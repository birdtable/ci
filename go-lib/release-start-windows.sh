#!/usr/bin/env bash
# release-start-windows: go-release.yml's job start, in a dry run, for a windows_* row that was built on a
# runner that cannot start it: every program (PE executable that is no DLL) in the folder the row's build pass
# uploaded starts on Windows. Its page: docs/go-release.md, "A Windows program must start".
#
# The program is run as <program> --version, in an empty folder, with no input. Its environment is PATH, which
# is %SystemRoot%\System32 and %SystemRoot% and nothing else, SystemRoot, and USERPROFILE, TEMP and TMP, one empty
# folder: no secret, no token, and none of the folders a runner's own PATH has, whose MinGW holds the DLLs a program
# may lack. That folder is in the account's own temporary folder, not below RUNNER_TEMP, whose drive other accounts
# may change: release-start-windows.ps1 says how it is made, judged and removed. A program is not started, and the job
# is red, when another account can change the folder or a name above it. It is not confined: it has the reach engine-command has in its own job, as the runner's user. It did not
# start when Windows refused to run it, when it was still running after START_SECONDS, or when it ended with a
# Windows error code, 0xC0000000 and up: 0xC0000135 is a DLL that is not there. Any other exit code, 0 or not,
# counts as started: a program need not know --version. A program that ends itself with a negative number reads as
# one that did not start, since Windows has one number for both.
#
# release-start-windows.ps1, beside this script, starts it and gives the exit code whole: Git Bash shows its low
# 8 bits alone, in which 0xC0000135 is 53. What the program prints goes to a file of its own, so it is
# never read as the answer.
#
# A windows_arm64 program is not started on another runner than an ARM64 one, and a line says so. A folder with no
# program (an archive, a DLL alone) is a warning.
#
# In (environment): TARGET (windows_<arch>), ENGINE (the folder, by its whole path), RUNNER_ARCH, RUNNER_TEMP, and
# START_SECONDS (30 when unset).
# Out: a line for each program; exit 1 when one does not start.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

name="go-release: start ${TARGET:-?}"
secs=${START_SECONDS:-30}
[[ $secs =~ ^[1-9][0-9]{0,3}$ ]] || red "$name: START_SECONDS '$secs' is not a number of seconds from 1 to 9999"
[[ ${TARGET:-} =~ ^windows_[a-z0-9_]+$ ]] || red "$name: the target is not a windows_* one"
[ -d "${ENGINE:-}" ] || red "$name: the engine's folder '${ENGINE:-}' is not a folder"
tmp=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/start.XXXXXX") || red "$name: no temporary folder"
starts=1
if [ "$TARGET" = windows_arm64 ] && [ "${RUNNER_ARCH:-}" != ARM64 ]; then starts=; fi

# number prints the little-endian number of $3 bytes (2 or 4) at offset $2 of file $1, or nothing past its end.
number() {
  od -An -v -tu1 -j "$2" -N "$3" "$1" 2>/dev/null |
    awk -v want="$3" '{ for (i = 1; i <= NF; i++) { n += $i * 256 ^ k; k++ } } END { if (k == want) printf "%d", n }'
}

# is_program says whether file $1 is a PE executable that is no DLL: "MZ", the header's offset at 60, "PE\0\0"
# there, and in the characteristics, 22 bytes on, the bit of an executable (0x0002) and not a DLL's (0x2000).
is_program() {
  local at flags
  [ "$(number "$1" 0 2)" = 23117 ] || return 1
  at=$(number "$1" 60 4)
  [ -n "$at" ] && [ "$(number "$1" "$at" 4)" = 17744 ] || return 1
  flags=$(number "$1" $((at + 22)) 2)
  [ -n "$flags" ] && [ $((flags & 0x0002)) != 0 ] && [ $((flags & 0x2000)) = 0 ]
}

start() { # $1 the program, $2 its name in the messages
  local dir said how='' code
  if ! dir=$(mktemp -d "$tmp/run.XXXXXX") || ! mkdir "$dir/work"; then red "$name: no temporary folder"; fi
  # By its path: no other powershell on the runner's PATH is meant.
  said=$("$(cygpath -S)/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned \
    -File "$(cygpath -w "$(dirname "${BASH_SOURCE[0]}")/release-start-windows.ps1")" \
    -Program "$(cygpath -w "$1")" -Work "$(cygpath -w "$dir/work")" \
    -Log "$(cygpath -w "$dir/log")" -Seconds "$secs" </dev/null 2>"$dir/error") || said="failed: $said"
  said=${said//$'\r'/}
  # What the .ps1 says beside its answer: the profile folder, and that it could not be removed.
  if [ -f "$dir/error" ]; then
    tr -d '\r' <"$dir/error" | sed -n 's/^profile: /  profile: /p' | cut -c1-300
    tr -d '\r' <"$dir/error" | sed -n "s/^warning: /::warning title=go-lib::$name: /p" | cut -c1-400
  fi
  # The program's own output, marked as its own: a line that starts with :: is no workflow command here, and the runner
  # ends a line at a \r too.
  [ ! -f "$dir/log" ] || tr -d '\r' <"$dir/log" | head -n 20 | cut -c1-300 | sed 's/^/  | /'
  if [[ $said =~ ^unsafe\ ([^[:cntrl:]]+)$ ]]; then
    bad "$name: $2 was not started: its profile folder is not safe from other accounts: ${BASH_REMATCH[1]}"
    return
  elif [[ $said =~ ^exit\ (0x[0-9A-F]{8})$ ]]; then
    code=${BASH_REMATCH[1]}
    if ((code >= 0xC0000000)); then
      how="ended with the Windows error code $code"
      case $code in
      0xC0000135) how+=": a DLL it needs is not there" ;;
      0xC0000139) how+=": a DLL it needs lacks a function it calls" ;;
      0xC000007B) how+=": a DLL it needs is for another architecture, or is damaged" ;;
      esac
    fi
  elif [ "$said" = running ]; then
    how="was still running after ${secs}s"
  elif [[ $said =~ ^refused\ ([0-9]+)$ ]]; then
    how="was refused by Windows, with error ${BASH_REMATCH[1]}"
  else
    # No answer of the four forms is no proof of a start.
    head -n 20 "$dir/error" | cut -c1-300 | sed 's/^/  | /'
    red "$name: $2 could not be run: release-start-windows.ps1 gave no answer; see the lines above"
  fi
  if [ -n "$how" ]; then
    bad "$name: $2 does not start: run with --version, it $how. The lines above are what it printed"
  else
    echo "$name: $2 starts (--version: exit code $code)"
  fi
}

programs=0
while IFS= read -r -d '' f; do
  is_program "$f" || continue
  programs=$((programs + 1))
  if [ -n "$starts" ]; then
    start "$f" "${f#"$ENGINE/"}"
  else
    echo "$name: ${f#"$ENGINE/"} was not started: the runner is ${RUNNER_ARCH:-unknown}"
    summary "$name: ${f#"$ENGINE/"} was not started: the runner is ${RUNNER_ARCH:-unknown}"
  fi
done < <(find -L "$ENGINE" -type f -print0)

[ "$programs" -gt 0 ] ||
  echo "::warning title=go-lib::$name: the engine holds no Windows program, so nothing was started"
exit "$failed"
