# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh: the encrypted file has one size with no input, a small one, two targets and one input too
# large, which is left out whole while a later one that fits goes in. The manifest names each target and
# says what became of its input, each input is whole under a name of the script's own, and the log has one
# line, the same each time.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  local d=a/testdata/fuzz
  seal_setup
  note FuzzNone
  seal
  want_sealed
  want_members manifest.json
  want_inputs '[{"package": "example.com/m/a", "target": "FuzzNone", "state": "no input"}]'
  grep -qE '^https://github\.com/FiloSottile/age/releases/download/v1\.4\.0/age-v1\.4\.0-linux-(amd64|arm64)\.tar\.gz$' "$seen/url" ||
    fail "age is fetched from another place: $(cat "$seen/url")"

  input $d/FuzzSmall/00aa 700
  input $d/FuzzLarge/00bb 8388608
  input $d/FuzzLater/00cc 12
  note FuzzSmall $d/FuzzSmall/00aa
  note FuzzLarge $d/FuzzLarge/00bb
  note FuzzLater $d/FuzzLater/00cc
  seal
  want_sealed
  want_members manifest.json 0001.input 0002.input
  want_inputs '[{"package": "example.com/m/a", "target": "FuzzNone", "state": "no input"},
    {"package": "example.com/m/a", "target": "FuzzSmall", "name": "00aa", "state": "saved", "file": "0001.input"},
    {"package": "example.com/m/a", "target": "FuzzLarge", "name": "00bb", "state": "too large"},
    {"package": "example.com/m/a", "target": "FuzzLater", "name": "00cc", "state": "saved", "file": "0002.input"}]'
  tar -xOf "$seen/plain.tar" 0001.input | cmp -s - "$work/$d/FuzzSmall/00aa" || fail "0001.input is not the input, whole"
}
break_file=go-lib/fuzz-seal.sh
break_from='  truncate -s "$full_bytes" "$1/plain.tar"
'
break_to=''
