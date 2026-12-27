# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: "rebuild": "dry-run" on a linux_* row, or on a row of any system but darwin and windows,
# is refused, on a tag and in a dry run, naming each such row. "always" on a linux_* row is not.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local rows='ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest","rebuild":"dry-run"},{"target":"darwin_arm64","os":"macos-15","rebuild":"dry-run"},{"target":"freebsd_amd64","os":"ubuntu-latest","rebuild":"dry-run"}]'
  local says='refused: engine-targets: "rebuild": "dry-run" is for darwin_* and windows_* rows alone, not linux_amd64 freebsd_amd64: any other row is built twice in every run'
  settings "$rows"
  want_exit 1
  want_says "$says"
  want_out engine '<unset>'
  dry_run "$rows"
  want_exit 1
  want_says "$says"
  settings 'ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest","rebuild":"always"}]'
  want_exit 0
  want_jq engine '[.[].pass] == ["build","rebuild"]' 'both legs of linux_amd64'
}
break_file=go-lib/release-settings.sh
break_from='test("^(darwin|windows)_") | not'
break_to='test("^(darwin|windows|linux|freebsd)_") | not'
