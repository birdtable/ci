# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: a row's rebuild that is neither "always" nor "dry-run" is refused, on a tag and in a dry
# run, in one line that names the row, what it is given and both values.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local value
  for value in '"never"' '"dry-run "' '""' true null '["dry-run"]'; do
    settings "ENGINE_TARGETS=[{\"target\":\"linux_amd64\",\"os\":\"ubuntu-latest\"},{\"target\":\"windows_amd64\",\"os\":\"windows-latest\",\"rebuild\":$value}]"
    want_exit 1
    want_says "refused: engine-targets: the rebuild of windows_amd64 is $value, not \"always\" or \"dry-run\""
    want_out engine '<unset>'
  done
  dry_run 'ENGINE_TARGETS=[{"target":"windows_amd64","os":"windows-latest","rebuild":"never"}]'
  want_exit 1
  want_says 'refused: engine-targets: the rebuild of windows_amd64 is "never", not "always" or "dry-run"'
}
break_file=go-lib/release-settings.sh
break_from='select(has("rebuild") and .rebuild != "always" and .rebuild != "dry-run")'
break_to='select(false)'
