# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A package that exists at the base and not at the head cannot be followed in the head's graph, so
# everything runs (rule 3), even when no package imported it.
change() { rm -r cli; }
check() {
	want full true
	want_reason "rule 3: ./cli is gone from the head, so its importers cannot be read"
}
break_from='				G) everything "rule 3: ./$a is gone from the head, so its importers cannot be read" ;;'
break_to='				G) ;;'
