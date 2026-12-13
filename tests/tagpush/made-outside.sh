# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a tag outside source's history. A task made a tag on a commit with no parent, and another on
# a commit before source: neither is source or past it, and each is red, naming the tag and source.
check() {
  fresh
  cm "$prod" second 'source is this one'
  g "$prod" push -q origin main 2>/dev/null
  SRC=$(g "$prod" rev-parse HEAD)
  g "$work" fetch -q origin
  g "$work" checkout -q --detach "$SRC"
  run go-lib/tag-push-source.sh "SOURCE=$SRC" "STATE=$state"
  want_exit 0
  local tree orphan
  tree=$(g "$work" rev-parse 'HEAD^{tree}')
  orphan=$(g "$work" commit-tree "$tree" -m 'a history of its own')
  g "$work" tag -a stray "$orphan" -m stray
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=
  want_exit 1
  want_says "the tag stray points to $orphan, which is not source $SRC or a descendant of it"
  g "$work" tag -d stray >/dev/null
  g "$work" tag before 'HEAD~1'
  run go-lib/tag-push-made.sh "SOURCE=$SRC" "STATE=$state" "OUT=$out/o" RUN_KEY=1-1 RECORDS=
  want_exit 1
  want_says 'the tag before points to'
  want_out tags '<unset>'
}
break_file=go-lib/tag-push-made.sh
break_from='git merge-base --is-ancestor "$SOURCE" "$c" ||'
break_to='true ||'
