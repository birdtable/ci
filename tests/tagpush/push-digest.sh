# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# Plant: a digest mismatch. The digest make named is another, the bundle is changed after it was made, or
# a second file sits beside it: each is red in hold, before anything is unbundled or pushed.
check() {
  made_v1
  push_clone
  hold 0000000000000000000000000000000000000000000000000000000000000000
  want_exit 1
  want_says "the bundle's digest is $bdig, not 0000"
  ! git -C "$work" tag | grep -qv ^v0$ || fail 'a tag was unbundled before the digest was checked'

  printf 'x' >>"$out/o/bundle/tags.bundle"
  hold
  want_exit 1
  want_says "the bundle's digest is"
  rm -rf "$out/o"
  made_v1
  push_clone
  printf 'x\n' >"$out/o/bundle/extra"
  hold "$(digest_of "$out/o/bundle")"
  want_exit 1
  want_says 'the bundle folder holds more than tags.bundle'
}
break_file=go-lib/tag-push-push.sh
break_from='[ "$digest" = "$BUNDLE_DIGEST" ] ||'
break_to='true ||'
