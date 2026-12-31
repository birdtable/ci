# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: a windows_amd64 cgo row on a hosted Ubuntu runner is refused on a tag, which would
# publish a program that nothing has started on Windows, and says so. A dry run builds it.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local rows='ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest"},{"target":"windows_amd64","os":"ubuntu-24.04","cgo":true}]'
  settings "$rows"
  want_exit 1
  want_says 'refused: engine-targets: windows_amd64 with cgo on ubuntu-24.04 builds on Linux, which is for a dry run alone: nothing starts its program on Windows before it is published. Name a windows-* runner for a tag'
  want_out engine '<unset>'
  dry_run "$rows"
  want_exit 0
}
break_file=go-lib/release-settings.sh
break_from='[ "${DRY_RUN:-false}" = true ] ||'
break_to='[ "${DRY_RUN:-false}" != "" ] ||'
