# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh, with attest: the signature goes into the release as attestation.json, and read and public
# count it among the assets. A second attempt signs anew: over the draft an earlier one left, the new signature
# replaces the old, and any other file that differs is refused as before. A draft that holds a signature nobody
# asked for is refused.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  signed_stage
  pub create
  want_exit 0
  grep -qxF "release create $tag --repo $repo --verify-tag --title $tag --notes-file stage/notes.md --draft stage/assets/$file attestation/attestation.json" "$stub/calls" ||
    fail "create did not take the asset and the signature: $(grep '^release' "$stub/calls")"

  # the draft GitHub then has
  signed_draft "$work/attestation/attestation.json" "$work/stage/assets/$file"
  pub read
  want_exit 0
  want_says "GitHub has the release of $tag: draft true, pre-release false, 2 assets, at $sha"
  pub read ATTEST=false
  want_exit 1
  want_says "holds [\"attestation.json\",\"$file\"], not the [\"$file\"] check staged"
  jq -c '.[0].assets |= map(select(.name != "attestation.json"))' "$stub/releases" >"$stub/releases.new" && mv "$stub/releases.new" "$stub/releases"
  pub read
  want_exit 1
  want_says "holds [\"$file\"], not the [\"attestation.json\",\"$file\"] check staged"

  # an earlier attempt's draft, with that attempt's signature
  echo 'an earlier signature' >"$work/earlier"
  signed_draft "$work/earlier" "$work/stage/assets/$file"
  pub hold
  want_exit 0
  want_says "an earlier attempt's unfinished draft of $tag is there, to be finished"
  rm -f "$stub/calls"
  pub create
  want_exit 0
  want_says "publish: $tag, the unfinished draft finished, 1 assets uploaded"
  grep -qxF "release upload $tag --repo $repo --clobber attestation/attestation.json" "$stub/calls" ||
    fail "the new signature did not replace the old: $(grep '^release' "$stub/calls")"

  # the same signature: nothing to upload
  signed_draft "$work/attestation/attestation.json" "$work/stage/assets/$file"
  rm -f "$stub/calls"
  pub create
  want_exit 0
  want_says "the unfinished draft finished, 0 assets uploaded"

  # another file that differs
  signed_draft "$work/attestation/attestation.json" "$work/earlier"
  pub create
  want_exit 1
  want_says "a release of $tag already exists, a draft whose $file is not the staged file"
  ! grep -q '^release' "$stub/calls" || fail "something was uploaded: $(grep '^release' "$stub/calls")"

  signed_draft "$work/attestation/attestation.json" "$work/stage/assets/$file"
  pub hold ATTEST=false
  want_exit 1
  want_says "a release of $tag already exists, a draft with attestation.json, which check did not stage"
}
break_from='if [ "$signed" = true ] && [ "$n" = "$bundle_name" ]; then
      stale=$n'
break_to='if [ "$signed" = true ]; then
      stale=$n'
