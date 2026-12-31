# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# fuzz-seal.sh's room: the largest input that fits beside the most a manifest may take goes in whole, and one
# byte more is left out. Either way the file has its one size.
# shellcheck source=tests/nightly/fuzz-seal-common.sh
. "$suite_dir/fuzz-seal-common.sh"
check() {
  # 8388608, less the end of the tar (1024), the manifest and its header (262144 and 512) and the input's header.
  local d=a/testdata/fuzz/FuzzA most=8124416
  seal_setup
  input $d/00aa $most
  note FuzzA $d/00aa
  seal
  want_sealed
  want_members manifest.json 0001.input
  input $d/00aa $((most + 1))
  seal
  want_sealed
  want_members manifest.json
  want_inputs '[{"package": "example.com/m/a", "target": "FuzzA", "name": "00aa", "state": "too large"}]'
}
break_file=go-lib/fuzz-seal.sh
break_from=' -gt "$room" ]'
break_to=' -gt "$full_bytes" ]'
