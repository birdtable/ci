# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a command that makes no folder is refused, and so is one that leaves a link in its place.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  pack true
  refused 'pack: refused: pack-command made no folder $RUNNER_TEMP/npm-archives'
  pack 'mkdir "$RUNNER_TEMP/real"; echo a >"$RUNNER_TEMP/real/a.tgz"; ln -s real "$RUNNER_TEMP/npm-archives"'
  refused 'pack: refused: pack-command made no folder $RUNNER_TEMP/npm-archives'
}
break_file=go-lib/npm-release.sh
break_from='[ -d "$dir" ] && [ ! -L "$dir" ]'
break_to='[ -e "$dir" ]'
