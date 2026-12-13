# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a tag that already exists. Between make and push someone put v1 on the remote: hold passes (the
# clone was made before), and push finds it with git ls-remote, refuses before it pushes, and the
# remote's v1 is left as it was.
check() {
  made_v1
  push_clone
  hold
  want_exit 0
  g "$prod" fetch -q origin
  g "$prod" tag -a v1 -m 'someone else' "$SRC"
  g "$prod" push -q origin refs/tags/v1 2>/dev/null
  local theirs
  theirs=$(git -C "$rem" rev-parse refs/tags/v1)
  run go-lib/tag-push-push.sh STEP=push "SOURCE=$SRC" 'TAGS=["v1"]' GH_TOKEN=t REMOTE="$rem"
  want_exit 1
  want_says "the tag v1 already exists on the remote: $theirs"
  [ "$(git -C "$rem" rev-parse refs/tags/v1)" = "$theirs" ] || fail 'the remote tag moved'
}
break_file=go-lib/tag-push-push.sh
break_from='[ -z "$listed" ] || refuse'
break_to='[ -n "x$listed" ] || refuse'
