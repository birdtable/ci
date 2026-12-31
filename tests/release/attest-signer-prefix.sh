# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh hold, with attest, under a gh that takes --signer-workflow as the start of the signer's name:
# the signer named whole passes, and a name that is only the start of the real one is refused all the same.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  signed_stage
  touch "$stub/older-gh"
  pub hold
  want_exit 0
  want_says "each signed by $signer at $signer_sha"
  local short
  for short in "${signer%aml}" "${signer%.yaml}"; do
    pub hold "SIGNER=$short"
    want_exit 1
    want_says "go-release: publish: $file is signed by [\"https://github.com/$signer@$signer_sha\"], not by $short"
    want_not_says "no release of"
  done
}
break_from='and startswith($s) and (.[($s | length):] | test("\\A(refs/[^@\\s]+|[0-9a-f]{40})\\z"))'
break_to='and startswith($s | rtrimstr("@"))'
