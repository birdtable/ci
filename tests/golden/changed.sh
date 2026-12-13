# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# golden-changed.sh: after -update, each changed or new file is copied under files/ with the diff of them
# all in goldens.diff and the commit in written-at-commit.txt; a deleted file is in the diff alone; a change
# outside testdata/ is warned; no change is a notice. A changed path that is a symlink, or passes through
# one, is refused by name and never copied, the others still are, and the step is red.
changed() { # $@ NAME=value
  run go-lib/golden-changed.sh "OUT=$out_dir/goldens" HEAD_SHA=0123456789abcdef0123456789abcdef01234567 "$@"
}
check() {
  put testdata/a.golden 'old a'
  put testdata/gone.golden 'gone'
  put testdata/sub/keep.golden 'kept'
  put docs/x.txt 'doc'
  put via/x.golden 'through'
  commit_work 'the branch' >/dev/null

  changed
  want_exit 0
  want_says '::notice::no golden changed'
  [ -d "$out_dir/goldens/files" ] || fail 'files/ is not made when nothing changed'
  [ ! -s "$out_dir/goldens/goldens.diff" ] || fail 'goldens.diff is not empty when nothing changed'
  [ "$(cat "$out_dir/goldens/written-at-commit.txt")" = 0123456789abcdef0123456789abcdef01234567 ] ||
    fail 'written-at-commit.txt is not HEAD_SHA'

  rm -rf "$out_dir/goldens"
  put testdata/a.golden 'new a'
  put testdata/b.golden 'brand new b'
  put 'docs/50%.txt' 'outside'
  put docs/x.txt 'doc, changed'
  rm "$work/testdata/gone.golden"
  changed
  want_exit 0
  want_says '5 file(s) changed:'
  want_says '::warning file=docs/x.txt::changed outside a testdata/ folder'
  want_says '::warning file=docs/50%25.txt::changed outside a testdata/ folder'
  want_not_says 'file=testdata/a.golden'
  [ "$(cat "$out_dir/goldens/files/testdata/a.golden")" = 'new a' ] || fail 'files/testdata/a.golden is not the changed file'
  [ "$(cat "$out_dir/goldens/files/testdata/b.golden")" = 'brand new b' ] || fail 'files/testdata/b.golden is not the new file'
  [ -f "$out_dir/goldens/files/docs/x.txt" ] || fail 'files/docs/x.txt is not copied'
  [ ! -e "$out_dir/goldens/files/testdata/gone.golden" ] || fail 'a deleted file is copied'
  [ ! -e "$out_dir/goldens/files/testdata/sub/keep.golden" ] || fail 'an unchanged file is copied'
  for want in 'diff --git a/testdata/gone.golden' '+brand new b' '+new a' '-old a' 'deleted file mode'; do
    grep -qF -- "$want" "$out_dir/goldens/goldens.diff" || fail "goldens.diff holds no '$want'"
  done

  # A symlink, new or in place of a file, and a folder replaced by a link, are refused by name; the rest is copied.
  rm -rf "$out_dir/goldens"
  rm -rf "$work/via"
  mkdir -p "$out_dir/elsewhere"
  ln -s "$out_dir/elsewhere" "$work/via"
  ln -s /etc/hostname "$work/testdata/link.golden"
  changed
  want_exit 1
  want_says '::error file=testdata/link.golden::testdata/link.golden is a symlink: it is not copied into the artifact'
  want_says '::error file=via/x.golden::via/x.golden passes through via, a symlink'
  want_says '::error file=via::via is a symlink: it is not copied into the artifact'
  want_says 'a changed path was refused (named above), so this step fails'
  [ ! -e "$out_dir/goldens/files/testdata/link.golden" ] && [ ! -L "$out_dir/goldens/files/testdata/link.golden" ] ||
    fail 'a symlink is copied into the artifact'
  [ -f "$out_dir/goldens/files/testdata/b.golden" ] || fail 'a refused path stops the copy of the others'
}
break_file=go-lib/golden-changed.sh
break_from='if [ -L "$f" ]; then'
break_to='if false; then'
