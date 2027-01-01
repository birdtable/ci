# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push-inputs.sh: input-artifact and input-sha256 pass together or not at all; one alone, a name that is
# no plain artifact name and a sha256 that is not 64 lowercase hex digits are refused.
sha=0123456789abcdef0123456789abcdef01234567
sum=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
inputs() { run go-lib/tag-push-inputs.sh TASKS=release DEFAULT_SOURCE=$sha "$@"; }
check() {
  local bad
  inputs INPUT_ARTIFACT= INPUT_SHA256=
  want_exit 0
  inputs INPUT_ARTIFACT=proofs INPUT_SHA256=$sum
  want_exit 0
  inputs INPUT_ARTIFACT=proofs INPUT_SHA256=
  want_exit 1
  want_says 'and one is set alone'
  inputs INPUT_ARTIFACT= INPUT_SHA256=$sum
  want_exit 1
  want_says 'and one is set alone'
  for bad in . .. -a a/b 'a b' 'a*' $'a\n::error::x'; do
    inputs "INPUT_ARTIFACT=$bad" INPUT_SHA256=$sum
    want_exit 1
    want_says 'input-artifact is not a plain artifact name'
    want_not_says '::error::x'
  done
  for bad in ${sum%?} ${sum}0 ${sum%?}A "sha256:$sum"; do
    inputs INPUT_ARTIFACT=proofs "INPUT_SHA256=$bad"
    want_exit 1
    want_says 'input-sha256 is not a sha256'
  done
}
break_file=go-lib/tag-push-inputs.sh
break_from='why=$(input_refusal "${INPUT_ARTIFACT:-}" "${INPUT_SHA256:-}") || refuse "$why"'
break_to=':'
