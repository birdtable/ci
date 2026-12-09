# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A file under a module that is not in modules has no owning directory: everything runs (rule 3).
prepare() {
	mkdir extra
	printf 'module example.com/extra\n\ngo 1.24\n' >extra/go.mod
	printf 'echo hi\n' >extra/run.sh
}
change() { printf 'echo again\n' >>extra/run.sh; }
check() {
	want full true
	want_reason "changes: everything runs: rule 3: no rule places extra/run.sh"
}
break_from='	*) esc "$1"; everything "rule 3: no rule places $_e"; return 0 ;;'
break_to='	*) return 0 ;;'
