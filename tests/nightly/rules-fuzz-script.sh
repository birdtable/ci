# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The rule holds fuzz-seal.sh whole, byte for byte: green as it is. Red for a key from a variable, on a line
# with a byte that is not UTF-8, which GNU grep would pass over, and on a plain one; for another folder for the
# key's file, a second copy of the plain tar, another kind of key, and one more comment.
# shellcheck source=tests/nightly/rules-fuzz-common.sh
. "$suite_dir/rules-fuzz-common.sh"
check() {
  local other='go-lib/fuzz-seal.sh: it is not the script whose sha256 this rule holds' s=go-lib/fuzz-seal.sh
  fresh
  rules
  want_exit 0

  mutate $s $'  read_key\n' $'  read_key\n  key=${SEAL_KEY:-$key} # \377\n' "$other"
  mutate $s $'  read_key\n' $'  read_key\n  key=${SEAL_KEY:-$key}\n' "$other"
  mutate $s 'here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)' 'here=${SEAL_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}' "$other"
  mutate $s '  mv "$1/sealed"' '  cp "$1/plain.tar" "$RUNNER_TEMP/api-calls-out/count"
  mv "$1/sealed"' "$other"
  mutate $s 'key_start=age1tagpq1' 'key_start=age1pq1' "$other"
  mutate $s 'set -uo pipefail' $'# one more comment\nset -uo pipefail' "$other"
}
break_file=go-lib/rules.sh
break_from='  [ "$(sha256 <"$lib/fuzz-seal.sh")" = "$seal_sum" ] ||'
break_to='  true ||'
