# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A base commit the checkout does not hold (a shallow fetch) makes git diff fail: everything runs
# (rule 1), never an empty diff.
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_BASE=1111111111111111111111111111111111111111; }
check() {
	want full true
	want_reason "changes: everything runs: rule 1: the diff could not be read (git diff exited 128)"
}
break_from='		everything "rule 1: the diff could not be read (git diff exited $status)"
'
break_to=''
