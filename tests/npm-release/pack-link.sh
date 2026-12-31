# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a symbolic link in the folder is refused, beside a good archive too, and so is a pipe.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  pack 'mkdir "$RUNNER_TEMP/npm-archives"; cd "$RUNNER_TEMP/npm-archives"; echo a >a.tgz; ln -s a.tgz b.tgz'
  refused 'pack: refused: $RUNNER_TEMP/npm-archives holds what is neither a file nor a folder: b.tgz'
  pack 'mkdir "$RUNNER_TEMP/npm-archives"; cd "$RUNNER_TEMP/npm-archives"; echo a >a.tgz; mkfifo pipe'
  refused 'pack: refused: $RUNNER_TEMP/npm-archives holds what is neither a file nor a folder: pipe'
}
break_file=go-lib/npm-release.sh
break_from='[ -z "$other" ]'
break_to='true'
