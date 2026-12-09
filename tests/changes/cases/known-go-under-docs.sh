# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Known bug 3: docs/** was matched before Go code, so a package under docs/ changed as a document and
# ran no test. Go code is row 2, ahead of documents (row 6), wherever it is.
change() { printf '// a comment\n' >>docs/mark/mark.go; }
check() {
	want_status 0
	want full false
	want test true
	want docs false
	want_set pkgs "./docs/mark"
	want domains '["misc"]'
}
break_from='		# 2. Go code, wherever it is.
'
break_to='		if matches "$f" "$docs_re"; then only_non_code=false; docs_files="$docs_files $fe"; continue; fi
		# 2. Go code, wherever it is.
'
