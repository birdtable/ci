# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The script's answer is one plain file of 40 small hex digits and a line end: anything else is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  no() {
    put pick.sh "$1"
    commit_work "$1" >/dev/null
    run go-lib/proof-join-source.sh JOB=source SOURCE_SCRIPT=pick.sh "DEFAULT_SOURCE=$X"
    want_exit 1
    want_says "$2"
    want_out source '<unset>'
  }
  shape="pick.sh's answer is not 40 small hex digits and a line end, and nothing else"
  no "printf '%s\n%s\n' $S $X >\"\$PROOF_SOURCE_FILE\"" "$shape"
  no "printf %s $S >\"\$PROOF_SOURCE_FILE\"" "$shape"
  no "printf '%s\n' $(printf %s "$T" | tr a A) >\"\$PROOF_SOURCE_FILE\"" "$shape"
  no "printf 'source=%s\n' $S >\"\$PROOF_SOURCE_FILE\"" "$shape"
  no ': >"$PROOF_SOURCE_FILE"' "$shape"
  no "echo $S" 'pick.sh wrote no plain file'
  no "echo $S >\"\$PROOF_SOURCE_FILE.x\"; ln -s \"\$PROOF_SOURCE_FILE.x\" \"\$PROOF_SOURCE_FILE\"" 'pick.sh wrote no plain file'
}
break_file=go-lib/proof-join-source.sh
break_from=$(cat <<'TEXT'
 || ! printf '%s\n' "$source" | cmp -s - "$answer"
TEXT
)
break_to=''
