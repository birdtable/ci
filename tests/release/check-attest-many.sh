# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-check.sh: with attest, more files than one attestation can name are refused: 1024, the checksums file
# with them.
# shellcheck source=tests/release/check-common.sh
. "$suite_dir/check-common.sh"
check() {
  notes
  mkdir -p "$work/built" "$work/rebuilt"
  local i sum
  put built/a0.txt x
  sum=$(sum256 "$work/built/a0.txt")
  for ((i = 0; i < 1024; i++)); do
    [ "$i" = 0 ] || printf 'x\n' >"$work/built/a$i.txt"
    printf '%s  a%s.txt\n' "$sum" "$i"
  done >"$work/checksums"
  cp "$work/checksums" "$work/built/checksums.txt"
  cp "$work/checksums" "$work/rebuilt/checksums.txt"
  stage ATTEST=true 'ASSETS=a*.txt'
  want_exit 1
  want_says 'go-release: check: the release has 1025 files: attest signs 1024 at most, in one attestation'
}
break_file=go-lib/release-check.sh
break_from='[ "$count" -le 1024 ]'
break_to='[ "$count" -le 1025 ]'
