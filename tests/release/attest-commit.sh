# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh hold, with attest: a signature made at the tag while it named another commit is refused.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  held
  signed_stage
  pub hold SHA=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
  refused "$signer at $signer_sha for $repo, $tag at 6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3"
  want_says "expected SourceRepositoryDigest"
}
break_from='--source-ref "refs/tags/$TAG" --source-digest "$SHA"'
break_to='--source-ref "refs/tags/$TAG"'
