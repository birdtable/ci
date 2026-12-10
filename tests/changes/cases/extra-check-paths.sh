# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# go-lib's path-gated extra-checks entries: a pull request switches on the entry whose glob a changed
# file matches and no other, and the match places no file, so README.md stays docs and runs no test.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_WHOLE_TREE_CHECKS=$'extra-check:docs:gen README.md\nextra-check:cross tools/**'; }
check() {
	want full false
	want test false
	want docs true
	want checks '{"lint": false, "api": false, "extra-check:docs:gen": true, "extra-check:cross": false}'
}
break_from='	extra-check:*) ;; # asks whether a file changed, and places none'
break_to='	no-such-check) ;;'
