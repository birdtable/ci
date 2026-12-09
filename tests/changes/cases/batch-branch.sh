# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A pull request from a branch matching batch-branch is a batch: everything runs (rule 4).
change() { printf 'more\n' >>docs/guide.md; }
settings() {
	export INPUT_BATCH_BRANCH='drain-*'
	export INPUT_HEAD_REF='drain-0412'
}
check() {
	want full true
	want_reason "changes: everything runs: rule 4: a batch (drain-0412)"
}
break_from='if [ -n "$batch_branch" ] && [ -n "$head_ref" ] && [[ $head_ref =~ $(list_re "$batch_branch") ]]; then'
break_to='if false; then'
