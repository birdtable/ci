# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a folder that is there before the command is refused, and the command does not run.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  mkdir -p "$out_dir/npm-archives"
  run go-lib/npm-release.sh STEP=pack 'PACK_COMMAND=echo it ran' ARCHIVES=npm-archives
  refused 'pack: refused: $RUNNER_TEMP/npm-archives is there before pack-command'
  want_not_says 'it ran'
}
break_file=go-lib/npm-release.sh
break_from='[ ! -e "$dir" ]'
break_to='true'
