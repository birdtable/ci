# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A file under testdata/ is package data (row 3), even when it looks like a document.
prepare() { printf 'golden\n' >shell/testdata/golden.md; }
change() { printf 'more\n' >>shell/testdata/golden.md; }
check() {
	want full false
	want test true
	want docs false
	want_has pkgs ./shell
}
break_from='		*/testdata/*) only_non_code=false; code_changed=true; place_pkg "$f" other; continue ;;'
break_to='		*/testdata-never/*) only_non_code=false; code_changed=true; place_pkg "$f" other; continue ;;'
