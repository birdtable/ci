# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: with attest, a file of the release named attestation.json, the name the signature takes, is
# refused, in a dry run too; without attest the name is the caller's to use.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  notes
  builds
  stage ATTEST=true
  want_exit 0
  want_out asset-count 4

  put built/attestation.json '{}'
  printf '%s  attestation.json\n' "$(sum256 "$work/built/attestation.json")" >>"$work/built/checksums.txt"
  cp "$work/built/checksums.txt" "$work/rebuilt/checksums.txt"
  local dry
  for dry in false true; do
    stage ATTEST=true "DRY_RUN=$dry" 'ASSETS=*.json'
    want_exit 1
    want_says '::error title=go-lib::go-release: check: the release has a file named attestation.json, the name attest gives the signature: name it otherwise'
    want_out assets '<unset>'
  done
  # built, but no asset
  stage ATTEST=true
  want_exit 0
  stage ATTEST=false 'ASSETS=*.json'
  want_exit 0
  want_out assets '["attestation.json","checksums.txt"]'
}
break_file=go-lib/release-check.sh
break_from='[ ! -e "$STAGE/assets/attestation.json" ] ||'
break_to='true ||'
