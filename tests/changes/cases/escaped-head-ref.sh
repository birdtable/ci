# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A branch name is chosen by whoever opens the pull request. A batch branch's name is printed escaped,
# so a newline in it cannot start a line of its own (a workflow command, say).
change() { printf 'more\n' >>README.md; }
settings() {
	export INPUT_BATCH_BRANCH='drain-*'
	export INPUT_HEAD_REF='drain-1'$'\n''::error::forged'
}
check() {
	want full true
	want_reason 'rule 4: a batch (drain-1\n::error::forged)'
	want_no_reason '
::error::forged'
}
break_from='	esc "$head_ref"
	everything "rule 4: a batch ($_e)"'
break_to='	everything "rule 4: a batch ($head_ref)"'
