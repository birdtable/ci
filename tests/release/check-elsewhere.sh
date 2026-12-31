# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: on a tag, a Windows program that was built on another system is named in the log and the
# summary as not started on Windows here, with what starts it: no job of a tag's run does. A dry run has its job
# start, and says nothing of it here, and neither does a run with no such row.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  local said='check: engine windows_amd64: built on Linux, not started on Windows here; the nightly dry run starts it' rows
  rows=$(jq -c 'map(if .pass == "build" and .target == "windows_amd64" then . + {os: "ubuntu-latest", elsewhere: true} else . end)' <<<"$twice")
  notes
  builds
  engines
  stage ENGINES=engines "ROWS=$rows"
  want_exit 0
  want_says "$said"
  want_summary "$said"
  want_not_says 'engine linux_amd64'

  stage ENGINES=engines "ROWS=${rows/ubuntu-latest/macos-15}"
  want_exit 0
  want_summary 'check: engine windows_amd64: built on macOS, not started on Windows here; the nightly dry run starts it'

  stage ENGINES=engines "ROWS=$rows" DRY_RUN=true TAG= VERSION=dry-run
  want_exit 0
  want_not_says 'not started on Windows'
  want_no_summary 'not started on Windows'

  stage ENGINES=engines
  want_exit 0
  want_not_says 'not started on Windows'

  # The dry run's runner cannot start an arm64 program, so no line says that it does.
  mv "$work/engines/engine-build-windows_amd64" "$work/engines/engine-build-windows_arm64"
  mv "$work/engines/engine-rebuild-windows_amd64" "$work/engines/engine-rebuild-windows_arm64"
  stage ENGINES=engines "ROWS=${rows//windows_amd64/windows_arm64}"
  want_exit 0
  want_summary 'check: engine windows_arm64: built on Linux, not started on Windows here, nor in a dry run'
  want_not_says 'the nightly dry run starts it'
}
break_file=go-lib/release-check.sh
break_from='select(.elsewhere == true)'
break_to='select(.elsewhere == "true")'
