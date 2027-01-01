# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh hold, with attest: a file whose signature holds passes, and gh is asked for every part of
# it: the bytes, the repository, the signing workflow and its commit, the tag and its commit, and a GitHub-hosted
# runner. One byte of the file changed after it was signed is refused.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  held
  grep -qxF "attestation verify stage/assets/$file --bundle attestation/attestation.json --repo $repo --signer-workflow $signer --signer-digest $signer_sha --source-ref refs/tags/$tag --source-digest $sha --deny-self-hosted-runners --format json" "$stub/calls" ||
    fail "gh was not asked for each part of the signature: $(grep attestation "$stub/calls")"

  # the last hex digit of the first line's checksum
  signed_stage
  sed '1s/^0/1/;1s/^[1-9a-f]/0/' "$suite_dir/attest/$file" >"$work/stage/assets/$file"
  ! cmp -s "$suite_dir/attest/$file" "$work/stage/assets/$file" || fail "the byte was not changed"
  pub hold
  refused "$signer at $signer_sha for $repo, $tag at $sha"
}
break_from='signed_by "$n"; done'
break_to=':; done'
