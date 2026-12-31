# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh, in a dry run: a windows_amd64 cgo row on ubuntu-latest or ubuntu-<nn>.<nn> has the image
# of go-lib/mingw.txt as its container, in both passes, with engine-image empty too. A row with no cgo, on
# another runner (an -arm label, ubuntu-slim and a Windows one) or for another target has none.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local image os row
  image=$(sed -n 's/^image //p' "$CI/go-lib/mingw.txt")
  for os in ubuntu-latest ubuntu-24.04; do
    dry_run "ENGINE_TARGETS=[{\"target\":\"windows_amd64\",\"os\":\"$os\",\"cgo\":true}]" ENGINE_IMAGE=
    want_exit 0
    want_jq engine "[.[] | [.pass, .container]] == [[\"build\",\"$image\"],[\"rebuild\",\"$image\"]]" "MinGW's image in both passes on $os"
    want_says "windows_amd64 built on Linux ($os) in $image"
  done
  for row in '"target":"windows_amd64","os":"ubuntu-24.04-arm","cgo":true' \
    '"target":"windows_amd64","os":"ubuntu-slim","cgo":true' '"target":"windows_amd64","os":"windows-latest","cgo":true' \
    '"target":"windows_amd64","os":"ubuntu-latest"' '"target":"windows_arm64","os":"ubuntu-latest","cgo":true'; do
    dry_run "ENGINE_TARGETS=[{$row}]"
    want_exit 0
    want_jq engine '[.[].container] | unique == [""]' "no container for {$row}"
    want_not_says 'built on Linux'
  done
}
break_file=go-lib/release-settings.sh
break_from='[0-9]{2}\\.[0-9]{2})$")))'
break_to='[0-9]{2}\\.[0-9]{2})")))'
