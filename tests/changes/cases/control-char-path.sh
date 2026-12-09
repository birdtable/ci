# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A changed path holding a newline runs everything (rule 3), and is printed escaped, on one line.
change() { printf 'x\n' >"docs/a"$'\n'"b.md"; }
check() {
	want full true
	want_reason 'rule 3: the path docs/a\nb.md holds a control character'
	want_no_reason 'docs/a
b.md'
}
break_from='		case $f in *[[:cntrl:]]*) everything "rule 3: the path $_e holds a control character" ;; esac'
break_to=''
