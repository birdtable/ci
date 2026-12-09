# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# A whole-tree check's input (.golangci.yml for lint) runs that check over every domain, and no test.
change() { printf 'linters: {}\n' >.golangci.yml; }
check() {
	want full false
	want test false
	want static true
	want checks '{"lint": true, "api": false}'
	want domains '["kernel","app","cli","misc"]'
	want_reason "static kernel: runs, for everything (lint: .golangci.yml)"
}
break_from='	check_on lint && ! $test && domains=$domain_names'
break_to=''
