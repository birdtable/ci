# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh hold, with attest: the right workflow's signature, made at another tag, is refused.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  held
  signed_stage
  local other
  # another tag of the same commit, and one the signed tag's name only starts with
  for other in v5.0.1 v5.0; do
    pub hold "TAG=$other"
    refused "$signer at $signer_sha for $repo, $other at $sha"
    want_says "expected SourceRepositoryRef to be refs/tags/$other, got refs/tags/$tag"
  done
}
break_from='--source-ref "refs/tags/$TAG" --source-digest "$SHA"'
break_to='--source-digest "$SHA"'
