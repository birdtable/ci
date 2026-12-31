# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh hold, with attest: a signature by another workflow is refused, and so is one by the same
# workflow at another commit.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  held
  signed_stage
  pub hold "SIGNER=${signer%release.yaml}other.yaml"
  refused "${signer%release.yaml}other.yaml at $signer_sha"
  pub hold SIGNER=birdtable/ci/.github/workflows/go-release.yml
  refused "birdtable/ci/.github/workflows/go-release.yml at $signer_sha"
  pub hold SIGNER_SHA=7777777777777777777777777777777777777777
  refused "$signer at 7777777777777777777777777777777777777777"
  want_says "expected BuildSignerDigest"
  # what hold is to compare with is no workflow, or no commit
  pub hold SIGNER=
  want_exit 1
  want_says "go-release: publish: no workflow to hold the signature to: ''"
  pub hold SIGNER_SHA=main
  want_exit 1
  want_says "go-release: publish: no commit to hold the signature's workflow to: 'main'"
}
break_from='--signer-workflow "$SIGNER" --signer-digest "$SIGNER_SHA"'
break_to='--signer-workflow "$SIGNER"'
