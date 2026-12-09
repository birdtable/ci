# shellcheck shell=bash disable=SC2016,SC2034
# (A case is sourced by tests/changes/lib.sh; its break strings are run.sh text, taken literally.)
# Known bug 1: a 10,000-file diff read through a pipe under pipefail. The reader stopped early, the
# writer died of SIGPIPE, and the pipeline's failure read as "the diff could not be read": everything
# ran for a diff of documents. The diff is read from a file, so it answers documents only.
change() {
	mkdir -p docs/many
	local i
	for ((i = 0; i < 10000; i++)); do printf 'page %d\n' "$i" >"docs/many/page-$i.md"; done
}
check() {
	want_status 0
	want full false
	want test false
	want docs true
	want_reason "… and 9950 more"
}
break_from='	git diff --name-only --no-renames -z "$base" "$head" >"$work/changed" 2>"$work/diff.err" || status=$?'
break_to='	{ git diff --name-only --no-renames -z "$base" "$head" | grep -qz . && git diff --name-only --no-renames -z "$base" "$head" >"$work/changed"; } 2>"$work/diff.err" || status=$?'
