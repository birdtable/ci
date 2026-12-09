# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Only an ordinary pull request is narrowed: a push runs everything (rule 4).
change() { printf 'more\n' >>README.md; }
settings() { export INPUT_EVENT=push; }
check() {
	want full true
	want_reason "rule 4: the event is push"
}
break_from='pull_request | pull_request_target) ;;
*) everything "rule 4: the event is ${event:-not given}" ;;'
break_to='*) ;;'
