# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# pack: a command that fails is refused, whatever it left, and it stops at its first failing line.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  pack 'mkdir "$RUNNER_TEMP/npm-archives"; echo a >"$RUNNER_TEMP/npm-archives/a.tgz"; exit 3'
  refused 'pack: refused: pack-command exited 3'
  pack 'mkdir "$RUNNER_TEMP/npm-archives"; false; echo a >"$RUNNER_TEMP/npm-archives/a.tgz"'
  refused 'pack: refused: pack-command exited 1'
}
break_file=go-lib/npm-release.sh
break_from='bash -euo pipefail -c "$PACK_COMMAND"'
break_to='bash -uo pipefail -c "$PACK_COMMAND"'
