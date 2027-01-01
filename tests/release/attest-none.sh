# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-publish.sh, with attest and no signature: every step refuses a release's tag by itself, whatever the
# job's if: let through. A test tag is not signed and passes without one, and so does a release that did not ask.
# shellcheck source=tests/release/attest-common.sh
. "$suite_dir/attest-common.sh"
check() {
  local s none="go-release: publish: attest asked for a signature on $tag's files and there is none: nothing is published unsigned"
  held
  signed_stage
  rm -f "$work/attestation/attestation.json"
  for s in hold create read public; do
    pub "$s"
    want_exit 1
    want_says "$none"
  done
  : >"$work/attestation/attestation.json"
  pub hold
  want_exit 1
  want_says "$none"
  pub hold BUNDLE=
  want_exit 1
  want_says "$none"
  ! grep -qE '^(release|api -X)' "$stub/calls" 2>/dev/null || fail "something was written: $(cat "$stub/calls")"

  pub hold MODE=test
  want_exit 0
  want_says "1 assets held to $file; no release of $tag yet"
  want_not_says "signed by"
  pub hold ATTEST=false
  want_exit 0
  want_not_says "signed by"
  pub hold ATTEST=yes
  want_exit 1
  want_says "go-release: publish: attest is 'yes', not true or false"

  # a file of the release's own under the signature's name
  signed_stage
  pub hold "ASSETS=[\"attestation.json\",\"$file\"]"
  want_exit 1
  want_says "go-release: publish: check's assets is not a JSON list of names without attestation.json"
}
break_from='[ "$MODE" != release ] || signed=true'
break_to=':'
