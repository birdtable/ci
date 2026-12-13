# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The task runner of tag-push's make and verify jobs is content/task.sh, which reads the caller's
# tools.lock. It accepts the release-binary line, `task linux amd64 <sha256> <https url>`, checked
# against its sha256, among other tools' lines of any form. It refuses the build line alone,
# `task build github.com/go-task/task/v3/cmd/task@<version>`, which setup-go-lib accepts but which needs
# Go, which these jobs do not set up, and ignores it beside a release-binary line for linux amd64; a file with no task line or none for linux amd64; a sha256 that
# is not the download's; and a url that is not https. The planted break keeps the build line beside the
# release-binary line, which then needs Go: red.
url=https://example.com/task_linux_amd64
lock() { # the next run's tools.lock: its lines
  put tools.lock "$@"
}
task_sh() { run content/task.sh LOCK=tools.lock "BIN=$out_dir/bin"; }
check() {
  stub_cmd curl 'while [ $# -gt 0 ]; do [ "$1" = -o ] && { o=$2; break; }; shift; done; printf "#!/bin/sh\necho task\n" >"$o"'
  local sha
  sha=$(printf '#!/bin/sh\necho task\n' | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)

  lock "task linux amd64 $sha $url"
  task_sh
  want_exit 0
  [ -x "$out_dir/bin/task" ] || fail "no task runner in the bin folder after the release-binary line"

  lock '# the pins' '' "task darwin arm64 $sha $url" "task linux amd64 $sha $url" 'gotestsum build gotest.tools/gotestsum@v1.12.0'
  task_sh
  want_exit 0

  printf 'task linux amd64 %s %s\r\n' "$sha" "$url" >"$work/tools.lock"
  task_sh
  want_exit 0

  lock 'task build github.com/go-task/task/v3/cmd/task@v3.54.0'
  task_sh
  want_exit 1
  want_says 'tools.lock builds task from source, which needs Go: pin a release binary'

  lock "task build example.invalid/no/such/task@v0.0.0" "task linux amd64 $sha $url"
  rm -rf "${out_dir:?}/bin"
  task_sh
  want_exit 0
  [ -x "$out_dir/bin/task" ] || fail "no task runner in the bin folder when a build line stands beside the release-binary line"

  lock "task linux amd64 $sha $url" "task build example.invalid/no/such/task@v0.0.0"
  rm -rf "${out_dir:?}/bin"
  task_sh
  want_exit 0

  lock "task darwin arm64 $sha $url"
  task_sh
  want_exit 1
  want_says 'tools.lock has no task line for linux amd64, the system content runs on'

  lock 'gotestsum build gotest.tools/gotestsum@v1.12.0'
  task_sh
  want_exit 1
  want_says 'tools.lock has no task line: extra-checks needs'

  rm -f "$work/tools.lock"
  task_sh
  want_exit 1
  want_says 'no tools.lock: extra-checks needs the task runner pinned there'

  lock "task linux amd64 $(printf '0%.0s' $(seq 1 64)) $url"
  task_sh
  want_exit 1
  want_says 'and the lock says 0000000000000000000000000000000000000000000000000000000000000000'

  lock "task linux amd64 $sha http://example.com/task"
  task_sh
  want_exit 1
  want_says 'is not https'
}
break_file=content/task.sh
break_from='awk '\''$2 != "build"'\'' "$work/tools.lock"'
break_to='awk '\''$2 != "buildx"'\'' "$work/tools.lock"'
