# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a tag outside source's history. A bundle whose digest is right holds v1 on a commit with a
# history of its own (so it verifies): hold refuses it by name and does not push.
check() {
  fresh
  local tree orphan
  tree=$(g "$prod" rev-parse 'HEAD^{tree}')
  orphan=$(g "$prod" commit-tree "$tree" -m 'a history of its own')
  g "$prod" tag -a v1 "$orphan" -m stray
  mkdir -p "$out/o/bundle"
  g "$prod" bundle create "$out/o/bundle/tags.bundle" refs/tags/v1 >/dev/null 2>&1
  bdig=$(digest_of "$out/o/bundle")
  push_clone
  hold
  want_exit 1
  want_says "the tag v1 points to $orphan, which is not source $SRC or a descendant of it"
  ! remote_refs | grep -q 'refs/tags/v1' || fail 'v1 reached the remote'
}
break_file=go-lib/tag-push-push.sh
break_from='git merge-base --is-ancestor "$SOURCE" "$c" ||'
break_to='true ||'
