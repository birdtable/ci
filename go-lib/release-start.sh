#!/usr/bin/env bash
# release-start: go-release.yml's engine job, for a darwin row on a macOS runner, after engine-path is
# uploaded: every Mach-O executable the row built holds an LC_UUID load command, in each of its
# architectures, and starts. macOS 26's dyld refuses a program with no LC_UUID, so without this a release
# could publish an engine that never starts. build and rebuild need every engine row green,
# so a red here publishes nothing. Its page: docs/go-release.md, "A darwin engine must start".
#
# It runs after the uploads, so a program that writes beside itself changes nothing uploaded. The program is
# run as <program> --version, in an empty folder, with no input and with PATH, HOME and TMPDIR alone in its
# environment, which holds no secret and no token. It is not confined: it has the reach engine-command has
# in the same job, running as the runner's user, who can write the runner's files. It did not start when a signal killed it, when it
# exited 126, 127 or 129 to 159 (a signal as a shell reports it: 134 is SIGABRT, dyld's), or when it was
# still running after START_SECONDS. Any other exit code, 0 or not, counts as started: a program need not
# know --version.
#
# A program for another architecture than the runner's is not started, and a line says so: its LC_UUID is
# still checked. A folder with no Mach-O executable (an archive, a library) is a warning.
#
# In (environment): TARGET (darwin_amd64 or darwin_arm64), ENGINE_PATH (engine-path, a folder in the
# working directory), RUNNER_ARCH (X64 or ARM64), RUNNER_TEMP, and START_SECONDS (30 when unset).
# Out: a line for each program; exit 1 when one has no LC_UUID or does not start.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

name="go-release: engine ${TARGET:-?}"
secs=${START_SECONDS:-30}
[[ $secs =~ ^[1-9][0-9]*$ ]] || red "$name: START_SECONDS '$secs' is not a number of seconds"
[ -d "${ENGINE_PATH:-}" ] || red "$name: engine-path '${ENGINE_PATH:-}' is not a folder"
tmp=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/start.XXXXXX") || red "$name: no temporary folder"

case ${TARGET:-}/${RUNNER_ARCH:-} in
darwin_amd64/X64 | darwin_arm64/ARM64) starts=1 ;;
darwin_amd64/* | darwin_arm64/*) starts= ;;
*) red "$name: the target is not darwin_amd64 or darwin_arm64" ;;
esac

# run_for runs a command in its own process group, and kills the group when the command ends or its time
# is up. macOS has no timeout(1), and a Go program ignores the SIGALRM an alarm before exec would leave it.
# $1 seconds, $2 the file for how it ended ("exit <n>", "signal <n>" or "timeout"), $3... the command
run_for() {
  perl -e '
    my ($secs, $ended, @cmd) = @ARGV;
    my $pid = fork;
    defined $pid or die "fork: $!\n";
    if (!$pid) { setpgrp(0, 0); exec { $cmd[0] } @cmd; exit 127 }
    setpgrp($pid, $pid);
    my $late = 0;
    $SIG{ALRM} = sub { $late = 1; kill "KILL", -$pid, $pid };
    alarm $secs;
    1 until waitpid($pid, 0) == $pid;
    my $status = $?;
    alarm 0;
    kill "KILL", -$pid;
    open my $f, ">", $ended or die "$ended: $!\n";
    print $f $late ? "timeout" : $status & 127 ? "signal " . ($status & 127) : "exit " . ($status >> 8);
    close $f or die "$ended: $!\n";
  ' "$@"
}

# uuid says whether every architecture of a Mach-O file holds LC_UUID: otool prints one "Load command 0"
# for each.
uuid() { # $1 the file
  local cmds
  cmds=$(otool -arch all -l "$1") || red "$name: otool could not read $1"
  awk '$0 == "Load command 0" { archs++ } $1 == "cmd" && $2 == "LC_UUID" { uuids++ }
    END { exit !(archs > 0 && uuids == archs) }' <<<"$cmds"
}

start() { # $1 the file
  local file=$1 ended how status=0 dir
  dir=$(mktemp -d "$tmp/run.XXXXXX") || red "$name: no temporary folder"
  mkdir "$dir/home" "$dir/work" || red "$name: no temporary folder"
  # An upload keeps no mode, and a caller's build may leave the file with none to run it by.
  [ -x "$file" ] || chmod u+x "$file" || red "$name: $file cannot be made executable"
  (cd "$dir/work" && run_for "$secs" "$dir/ended" /usr/bin/env -i PATH=/usr/bin:/bin HOME="$dir/home" TMPDIR="$dir/home" \
    "$file" --version) </dev/null >"$dir/log" 2>&1 || status=$?
  # The program's own output, marked as its own: a line that starts with :: is no workflow command here. That
  # is no filter (the runner finds ##[ anywhere in a line, and a carriage return is kept), and none is needed:
  # engine-command prints unfiltered in the same job.
  head -n 20 "$dir/log" | cut -c1-300 | sed 's/^/  | /'
  ended=$(cat "$dir/ended" 2>/dev/null)
  [ "$status" = 0 ] && [ -n "$ended" ] || red "$name: $file could not be run: see the lines above"
  how=
  case $ended in
  timeout) how="was still running after ${secs}s" ;;
  signal\ *) how="was killed by signal ${ended#signal }" ;;
  exit\ 126 | exit\ 127) how="ended with ${ended/exit/exit code}: it could not be executed" ;;
  exit\ 129 | exit\ 1[345][0-9])
    status=${ended#exit }
    how="ended with exit code $status: killed by signal $((status - 128))"
    ;;
  esac
  if [ -n "$how" ]; then
    bad "$name: ${file#"$PWD/"} does not start: run with --version, it $how. The lines above are what it printed"
  else
    echo "$name: ${file#"$PWD/"} starts (--version: $ended)"
  fi
}

programs=0
while IFS= read -r -d '' f; do
  kind=$(file -b "$f")
  case $kind in *Mach-O*executable*) ;; *) continue ;; esac
  programs=$((programs + 1))
  if uuid "$f"; then
    echo "$name: ${f#"$PWD/"} holds LC_UUID"
  else
    bad "$name: ${f#"$PWD/"} has no LC_UUID load command, and macOS refuses to start a program without one: take -Wl,-no_uuid out of cgo-ldflags-darwin, cgo-ldflags and engine-command's own linker flags"
  fi
  if [ -n "$starts" ]; then
    start "$f"
  else
    echo "$name: ${f#"$PWD/"} was not started: the runner is ${RUNNER_ARCH:-unknown}"
  fi
done < <(find -L "$PWD/$ENGINE_PATH" -type f -print0)

[ "$programs" -gt 0 ] ||
  echo "::warning title=go-lib::$name: $ENGINE_PATH holds no Mach-O executable, so nothing was checked for LC_UUID or started"
exit "$failed"
