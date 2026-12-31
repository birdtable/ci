# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a folder with files and no .tgz file is refused; a folder of that name is no file.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  pack 'mkdir -p "$RUNNER_TEMP/npm-archives/a.tgz"; echo a >"$RUNNER_TEMP/npm-archives/a.tar"'
  refused 'pack: refused: $RUNNER_TEMP/npm-archives holds no .tgz file'
}
break_file=go-lib/npm-release.sh
break_from='-type f -name '\''*.tgz'\'''
break_to='-name '\''*.tgz'\'''
