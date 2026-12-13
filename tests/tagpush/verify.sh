# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# tag-push-verify.sh: before verify's tasks run, the checkout is at source and holds each tag push read
# back; a tag the clone lacks, no tag, a tag that is not a plain name and another checkout are refused.
check() {
  fresh
  run go-lib/tag-push-verify.sh "SOURCE=$SRC" 'TAGS=["v0"]'
  want_exit 0
  want_says '1 tags in the clone'

  run go-lib/tag-push-verify.sh "SOURCE=$SRC" 'TAGS=["v0","v9"]'
  want_exit 1
  want_says 'the tag v9 pushed is not in the clone'

  run go-lib/tag-push-verify.sh "SOURCE=$SRC" 'TAGS=[]'
  want_exit 1
  want_says 'push named no tags'

  run go-lib/tag-push-verify.sh "SOURCE=$SRC" 'TAGS=["-x"]'
  want_exit 1
  want_says "the tag '-x' is not a plain tag name"

  cm "$work" local.txt 'a later commit'
  run go-lib/tag-push-verify.sh "SOURCE=$SRC" 'TAGS=["v0"]'
  want_exit 1
  want_says "not source $SRC"
}
break_file=go-lib/tag-push-verify.sh
break_from='>/dev/null || refuse "the tag $t pushed'
break_to='>/dev/null || [ -n "$t" ] || refuse "the tag $t pushed'
