# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A change to the domains file is read at the base (rule 7) and runs everything.
change() { printf 'web     app/web\n' >>.github/ci/domains.txt; }
check() {
	want full true
	want_reason "rule 7: the domains file changed (.github/ci/domains.txt)"
	want domains '["kernel","app","cli","misc"]'
}
break_from='			if [ "$f" = "$domains_file" ]; then everything "rule 7: the domains file changed ($fe)"'
break_to='			if false; then :'
