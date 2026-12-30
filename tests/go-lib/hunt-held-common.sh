# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# What the hunt-held-* cases share. The word stands for what a run holds back: made at run time, and
# never printed here, so these helpers do not print the log either.
word=quok$RANDOM$RANDOM
pa=example.com/m/a
pb=example.com/m/b

# ev writes one go test -json event: $1 action, $2 package, $3 test (empty: none), $4 output.
ev() {
  jq -nc --arg a "$1" --arg p "$2" --arg t "$3" --arg o "${4:-}" \
    '{Action: $a, Package: $p} + (if $t == "" then {} else {Test: $t} end) + (if $o == "" then {} else {Output: ($o + "\n")} end)'
}

# counts runs test-counts over work/e.jsonl with the NAME=value pairs given.
counts() {
  run actions/test-counts/run.sh JSON=e.jsonl EVERY_PACKAGE=false "$@"
}

want_status() { [ "$status" = "$1" ] || fail "exit status: want $1, got $status"; }
# The word, in either case of letters, in neither the log nor the summary.
no_word() {
  ! grep -qiF -- "$word" "$out_dir/log" "$out_dir/summary" || fail "the word is in the log or the summary"
}
has_word() { grep -qF -- "$word" "$out_dir/log" || fail "the word is not in the log"; }
log_has() { grep -qF -- "$1" "$out_dir/log" || fail "the log: want a line holding '$1'"; }
