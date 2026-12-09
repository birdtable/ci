# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A head whose graph cannot load (an import of a package the pull request deleted) runs everything.
change() { rm -r kernel/jobs; }
check() {
	want full true
	want_reason "rule 2: the selector exited 1 (.)"
}
break_from='			everything "rule 2: the selector exited $status ($m)"
			return 1'
break_to='			return 1'
