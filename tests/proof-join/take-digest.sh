# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# An archive is kept when its sha256 is the one GitHub recorded, and refused when it is another.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  want_says 'race-1, artifact 9001: '
  cmp -s "$zips/1.zip" "$state/archives/race-1.zip" || fail 'race-1.zip is not the archive that was served'
  cmp -s "$zips/2.zip" "$state/archives/race-2.zip" || fail 'race-2.zip is not the archive that was served'
  answer "$R/actions/artifacts/9002/zip" <"$zips/1.zip"
  take
  want_exit 1
  want_says "the archive of race-2 has the sha256 $(sum_of "$zips/1.zip"), and GitHub recorded sha256:$(sum_of "$zips/2.zip")"
}
break_file=go-lib/proof-join-take.sh
break_from='[ "sha256:$got" = "$digest" ] ||'
break_to='true ||'
