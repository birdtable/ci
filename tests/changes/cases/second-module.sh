# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A second module listed in modules is read too: a change to its package reaches it, and a file loose
# at its root runs every package of that module.
prepare() {
	mkdir -p tools/gate/check
	printf 'module example.com/gate\n\ngo 1.24\n' >tools/gate/go.mod
	printf 'package check\n' >tools/gate/check/check.go
	printf 'gate     tools/gate/...\n' | cat - .github/ci/domains.txt >domains.new
	mv domains.new .github/ci/domains.txt
}
change() { printf '// a comment\n' >>tools/gate/check/check.go; }
settings() { export INPUT_MODULES='[".", "tools/gate"]' INPUT_TREE_WIDE=''; }
check() {
	want_reason "tree-wide: tools/gate/check/check.go"
}
break_from='default_tree_wide="go.mod${nl}go.sum$nl**/go.mod$nl**/go.sum${nl}tools/**'
break_to='default_tree_wide="go.mod${nl}go.sum$nl**/go.mod$nl**/go.sum${nl}tools-never/**'
