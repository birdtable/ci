# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# tag-push-source.sh: the checkout is at source and a branch or tag of the remote holds source, and the
# tags before the tasks are written down; a source no remote ref holds (a commit made here alone) and a
# checkout at another commit are refused.
check() {
  fresh
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  want_says "source $SRC is on the remote"
  [ "$(cut -d' ' -f1 "$state/tags.before")" = refs/tags/v0 ] || fail "the tags before: '$(cat "$state/tags.before")'"

  cm "$work" local.txt 'a commit nobody pushed'
  local lone
  lone=$(g "$work" rev-parse HEAD)
  run go-lib/tag-push-source.sh "SOURCE=$lone" "STATE=$state"
  want_exit 1
  want_says "source $lone is not on the remote"

  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 1
  want_says "the checkout is at $lone, not source $SRC"
}
break_file=go-lib/tag-push-source.sh
break_from='[ -n "$holders" ] ||'
break_to='[ -n "x$holders" ] ||'
