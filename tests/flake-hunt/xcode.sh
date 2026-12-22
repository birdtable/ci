# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# xcode-27 is macOS by a label that does not say so, so its rows are in hunt-macos, under macos-max-parallel.
# A hunt refuses the label today: its list of runners has no xcode-. So the split is read from a copy of the
# script whose list has it, and a label that gets into the list later is split right.
check() {
  run go-lib/flake-hunt.sh TEST=TestA 'SYSTEMS=["xcode-27"]'
  want_exit 1
  want_says 'systems names xcode-27, which is not a runner the standard uses'

  local from=$CI CI=$out_dir/wide
  mkdir -p "$CI"
  cp -R "$from/go-lib" "$CI/"
  sed 's/^standard=.\["ubuntu-latest", /&"xcode-27", /' "$from/go-lib/flake-hunt.sh" >"$CI/go-lib/flake-hunt.sh"
  run go-lib/flake-hunt.sh TEST=TestA 'SYSTEMS=["ubuntu-latest","xcode-27","macos-latest"]' SHARDS=2
  want_exit 0
  want_jq hunt-by-os '[.macos[].runner] == ["xcode-27","xcode-27","macos-latest","macos-latest"]' "both macOS runners' rows in the macOS half"
  want_jq hunt-by-os '[.other[].runner] == ["ubuntu-latest","ubuntu-latest"]' 'Linux alone in the other half'
  want_jq run '. == {hunt: true, "hunt-macos": true}' 'both halves on'
}
break_file=go-lib/flake-hunt.sh
break_from='  if is_macos "$s"; then printf '"'"'%s\n'"'"' "$s"; fi'
break_to='  if [[ $s = macos-* ]]; then printf '"'"'%s\n'"'"' "$s"; fi'
