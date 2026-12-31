# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: a windows_* row whose runner is not a Windows one builds on a tag as in a dry run, and its
# row says elsewhere, by which check names it. The matrix of the job start holds it in a dry run alone: a tag
# has none, and does not run the job.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local image rows='ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest"},{"target":"windows_amd64","os":"ubuntu-24.04","cgo":true},{"target":"windows_arm64","os":"windows-latest"}]'
  image=$(sed -n 's/^image //p' "$CI/go-lib/mingw.txt")
  settings "$rows"
  want_exit 0
  want_jq engine "[.[] | select(.target == \"windows_amd64\") | .container] == [\"$image\",\"$image\"]" "MinGW's image in both passes"
  want_jq engine '[.[] | select(has("elsewhere")) | [.pass, .target, .elsewhere]] == [["build","windows_amd64",true]]' 'elsewhere on the one build row'
  want_out start '[]'
  want_jq run '.start == false' 'no start on a tag'
  want_not_says 'the job start takes'

  dry_run "$rows"
  want_exit 0
  want_out start '[{"target":"windows_amd64"}]'
  want_jq run '.start == true' 'a start in a dry run'
  want_says 'the job start takes: windows_amd64'

  dry_run
  want_exit 0
  want_out start '[]'
  want_jq run '.start == false' 'no start with no such row'
}
break_file=go-lib/release-settings.sh
break_from='select($dry and .elsewhere)'
break_to='select(.elsewhere)'
