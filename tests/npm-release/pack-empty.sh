# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a folder with nothing in it is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  pack 'mkdir "$RUNNER_TEMP/npm-archives"'
  refused 'pack: refused: $RUNNER_TEMP/npm-archives holds no .tgz file'
}
break_file=go-lib/npm-release.sh
break_from='[ -n "$packed" ]'
break_to='true'
