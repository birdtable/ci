# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh takes the public key from the file beside it alone, and only one line of the one kind: with
# any other text there it is red with the one line, fetches nothing and leaves no file. A
# fuzz-recipient.txt in the caller's checkout changes nothing.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local file name forms t
  seal_setup
  file=$ci/go-lib/fuzz-recipient.txt
  note FuzzA
  put fuzz-recipient.txt none
  put go-lib/fuzz-recipient.txt none
  seal
  want_sealed

  forms=("empty=" "an empty line="$'\n' "no key yet=no public key yet"$'\n' "no line end=$key"
    "two keys=$key"$'\n'"$key"$'\n' "a comment before it=# ours"$'\n'"$key"$'\n' "a space after it=$key "$'\n'
    "one character more=${key}q"$'\n' "one character less=${key%q}"$'\n' "a character bech32 has not=${key%q}b"$'\n'
    "capitals=${key%q}Q"$'\n' "a CR=${key%q}"$'\r\n' "another kind, as long=age1pq1${key#age1tagpq1}qqq"$'\n'
    "an SSH key=ssh-ed25519 AAAA"$'\n')
  for t in "${forms[@]}"; do
    name=${t%%=*}
    printf '%s' "${t#*=}" >"$file"
    rm -f "$seen/url"
    seal
    want_refused "a key file that is $name"
    [ ! -e "$seen/url" ] || fail "with a key file that is $name, age was fetched"
  done
  rm "$file"
  seal
  want_refused "no key file"
}
break_file=go-lib/fuzz-seal.sh
break_from=' = "$key_length" ] || exit 1'
break_to=' = "$key_length" ] || true'
