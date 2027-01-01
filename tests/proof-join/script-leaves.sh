# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The join-script leaves one plain file within the limit. No file, two, a link, a folder or a file over the limit is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  local script says
  handed
  put none.sh 'echo nothing'
  put two.sh 'echo a >"$PROOF_OUT/a"' 'echo b >"$PROOF_OUT/b"'
  put link.sh 'ln -s /etc/hosts "$PROOF_OUT/a"'
  put folder.sh 'mkdir "$PROOF_OUT/a"'
  put big.sh 'dd if=/dev/null of="$PROOF_OUT/a" bs=1 seek=104857601 2>/dev/null'
  commit_work one >/dev/null
  while IFS='|' read -r script says; do
    joined_by "$script"
    want_exit 0
    left
    want_exit 1
    want_says "$says"
    [ -z "$(answer_of sha256)" ] || fail "$script: want no sha256 of a refused file"
  done <<'SAYS'
none.sh|holds 0 entries, and it is one file
two.sh|holds 2 entries, and it is one file
link.sh|holds a, which is a link
folder.sh|holds a, which is not a plain file
big.sh|of 104857601 bytes, over the limit of 104857600
SAYS
}
break_file=content/artifact-fetched.sh
break_from='[ "$n" -eq 1 ] ||'
break_to='true ||'
