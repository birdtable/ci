# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# fuzz.sh's notes for the next step: in a run that is neither private nor internal, one line for each failing
# target with the inputs go test added, none that were there before, and the output failed-targets; what an
# earlier run left is gone. A green run and a private one leave no notes and no output.
# shellcheck source=tests/nightly/fuzz-common.sh
. "$suite_dir/fuzz-common.sh"
check() {
  local d=a/testdata/fuzz at notes=$out_dir/fuzz-notes.jsonl
  put $d/FuzzOne/old 'go test fuzz v1'
  targets "
  case \$name in
  FuzzGreen) exit 0 ;;
  FuzzOne) echo x >a/testdata/fuzz/FuzzOne/new ;;
  FuzzTwo) mkdir -p a/testdata/fuzz/FuzzTwo; echo x >a/testdata/fuzz/FuzzTwo/one; echo x >a/testdata/fuzz/FuzzTwo/two ;;
  esac
  exit 1" FuzzGreen FuzzNone FuzzOne FuzzTwo
  mkdir -p "$out_dir"
  echo stale >"$notes"
  fuzz VISIBILITY=public
  want_exit 1
  want_out failed-targets 3
  at=$(cd "$work" && pwd -P)/$d
  jq -se --arg at "$at" '. == [{package: "example.com/m/a", target: "FuzzNone", files: []},
    {package: "example.com/m/a", target: "FuzzOne", files: [$at + "/FuzzOne/new"]},
    {package: "example.com/m/a", target: "FuzzTwo", files: [$at + "/FuzzTwo/one", $at + "/FuzzTwo/two"]}]' "$notes" >/dev/null ||
    fail "the notes: got $(cat "$notes")"
  want_not_says "$notes"
  want_not_says '"files"'

  fuzz VISIBILITY=private
  want_exit 1
  want_out failed-targets '<unset>'
  [ ! -e "$notes" ] || fail "a private run left notes"
  targets 'exit 0' FuzzGreen
  fuzz VISIBILITY=public
  want_exit 0
  want_out failed-targets '<unset>'
  [ ! -e "$notes" ] || fail "a green run left notes"
}
break_file=go-lib/fuzz.sh
break_from='  note "$2" "$3" "$added"'
break_to='  note "$2" "$3" "$after"'
