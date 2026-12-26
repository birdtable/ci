# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh: an entry that is neither a file nor a folder is refused, and nothing is put in TO.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
check() {
  local target
  # An entry that names a file, a folder, and nothing.
  for target in file folder nowhere; do
    fresh
    rm -rf "$work/files"
    put files/file 'text'
    put files/folder/file 'text'
    ln -s "$target" "$work/files/entry"
    zipped down/release-build.zip files
    hold one NAME=release-build "DIGEST=$digest" FROM=down
    want_exit 1
    want_says '::error title=go-lib::go-release: artifacts: release-build: its zip holds an entry that is neither a file nor a folder'
    want_none
  done
}
break_file=go-lib/release-artifacts.sh
break_from='[ -z "$other" ] ||'
break_to='[ -n "$1" ] ||'
