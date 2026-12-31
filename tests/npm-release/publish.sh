# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# publish: the command runs in the working directory; one that fails is refused, at its first failing
# line; and a step that is none of the three is refused.
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  put publish.sh 'echo publishing'
  run go-lib/npm-release.sh STEP=publish 'PUBLISH_COMMAND=bash publish.sh'
  want_exit 0
  want_says publishing
  want_says 'publish: publish-command is done'
  run go-lib/npm-release.sh STEP=publish 'PUBLISH_COMMAND=false; echo went on'
  refused 'publish: refused: publish-command exited 1: what it published before that stays published'
  want_not_says 'went on'
  run go-lib/npm-release.sh STEP=other
  refused 'other: refused: npm-release.sh takes guard, pack or publish'
}
break_file=go-lib/npm-release.sh
break_from='bash -euo pipefail -c "$PUBLISH_COMMAND"'
break_to='bash -uo pipefail -c "$PUBLISH_COMMAND"'
