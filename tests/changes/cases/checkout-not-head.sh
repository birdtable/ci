# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# The graph is read from the working tree, so a checkout of any commit but the head runs everything
# (rule 2).
change() { printf '// a comment\n' >>cli/cli.go; }
settings() { git update-ref HEAD "$(git rev-parse HEAD~1)"; }
check() {
	want full true
	want_reason "rule 2: the checkout is not the head commit"
}
break_from='		everything "rule 2: the checkout is not the head commit $head"'
break_to='		:'
