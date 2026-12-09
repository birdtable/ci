# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A document change runs the docs-tests packages' unit tests.
change() { printf 'more\n' >>docs/guide.md; }
settings() { export INPUT_DOCS_TESTS='./cli'; }
check() {
	want full false
	want docs true
	want test true
	want_set pkgs ./cli
}
break_from='	for d in $docs_tests; do has "$reached" "$d" || docs_reached="$docs_reached$d$nl"; done'
break_to='	:'
