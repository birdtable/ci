# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# tag-push-push.sh, the green run: the bundle's digest is make's, the tag unbundles at a commit past
# source, git ls-remote finds none, and the push writes refs/tags/v1 alone at that object: no branch
# moves, and the other tags stay. A tag twice in TAGS, a name that is not plain and a step that is not
# hold or push are refused.
check() {
  made_v1
  push_clone
  local main_before
  main_before=$(remote_refs | grep '^refs/heads/main ' | cut -d' ' -f2)
  hold
  want_exit 0
  want_says 'tag-push: 1 tags, each at source or past it: v1'
  run go-lib/tag-push-push.sh STEP=push "SOURCE=$SRC" 'TAGS=["v1"]' GH_TOKEN=t REMOTE="$rem"
  want_exit 0
  want_out tags '["v1"]'
  [ "$(git -C "$rem" rev-parse refs/tags/v1)" = "$(g "$work" rev-parse refs/tags/v1)" ] || fail 'the remote has v1 at another object'
  [ "$(remote_refs | grep -c '^refs/heads/')" = 1 ] || fail 'a branch was made'
  [ "$(remote_refs | grep '^refs/heads/main ' | cut -d' ' -f2)" = "$main_before" ] || fail 'main moved'
  [ "$(remote_refs | grep -c '^refs/tags/')" = 2 ] || fail "the remote's tags: $(remote_refs | grep refs/tags/)"

  run go-lib/tag-push-push.sh STEP=hold "SOURCE=$SRC" 'TAGS=["v1","v1"]' BUNDLE_DIR=x BUNDLE_DIGEST=x
  want_exit 1
  want_says 'the tag v1 is named twice'
  run go-lib/tag-push-push.sh STEP=hold "SOURCE=$SRC" 'TAGS=["--delete"]' BUNDLE_DIR=x BUNDLE_DIGEST=x
  want_exit 1
  want_says "the tag '--delete' is not a plain tag name"
  run go-lib/tag-push-push.sh STEP=other "SOURCE=$SRC" 'TAGS=["v1"]'
  want_exit 1
  want_says "no step 'other'"
}
break_file=go-lib/tag-push-push.sh
break_from='--atomic "$remote"'
break_to='--atomic --delete "$remote"'
