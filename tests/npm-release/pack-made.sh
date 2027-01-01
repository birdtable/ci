# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: the command runs in the working directory, and each .tgz it made is named, one in a folder too.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  put pack.sh 'mkdir -p "$RUNNER_TEMP/npm-archives/sub"' 'echo a >"$RUNNER_TEMP/npm-archives/a.tgz"' \
    'echo b >"$RUNNER_TEMP/npm-archives/sub/b.tgz"' 'echo list >"$RUNNER_TEMP/npm-archives/list.json"'
  pack 'bash pack.sh'
  want_exit 0
  want_says 'pack: a.tgz'
  want_says 'pack: sub/b.tgz'
  want_not_says list.json
}
break_file=go-lib/npm-release.sh
break_from='done <<<"$packed"'
break_to='done <<<"a.tgz"'
