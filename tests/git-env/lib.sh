#!/usr/bin/env bash
# The git-env suite: bash tests/run.sh git-env from the repository's root. It runs a suite that makes
# its own repositories, with GIT_DIR, GIT_WORK_TREE and GIT_INDEX_FILE naming a throwaway one, and
# holds that one's config, refs and index untouched (tests/git-env.sh). Both ways in are run: run.sh,
# and the suite's own lib.sh. Needs bash, jq and git.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
# shellcheck source=/dev/null
. "$root/tests/git-env.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

git init -q "$tmp/victim"
git -C "$tmp/victim" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q --allow-empty -m victim
state() {
	cat "$tmp/victim/.git/config"
	git -C "$tmp/victim" for-each-ref
	[ ! -f "$tmp/victim/.git/index" ] || git hash-object "$tmp/victim/.git/index"
}
# The two helpers hold one list each, the same one.
sh_names=$(sed -n 's/^unset //p' "$root/tests/git-env.sh" | tr ' ' '\n')
node_names=$(grep -o '"GIT_[A-Z_]*"' "$root/public-text/git-env.mjs" | tr -d '"')
if [ -n "$sh_names" ] && [ "$sh_names" = "$node_names" ]; then
	echo "ok   the two helpers name the same variables"
else
	echo "FAIL tests/git-env.sh and public-text/git-env.mjs name different variables"
	exit 1
fi

state >"$tmp/before"

red=0
for way in "tests/run.sh validate-sha" "tests/validate-sha/lib.sh"; do
	status=0
	# $way is a script and its argument, so it is split on purpose. The variables are this child's alone.
	# shellcheck disable=SC2086
	(cd "$root" && GIT_DIR="$tmp/victim/.git" GIT_WORK_TREE="$tmp/victim" GIT_INDEX_FILE="$tmp/victim/.git/index" bash $way) >"$tmp/log" 2>&1 || status=$?
	state >"$tmp/after"
	if [ "$status" -eq 0 ] && cmp -s "$tmp/before" "$tmp/after"; then
		echo "ok   $way leaves the named repository as it was"
	else
		echo "FAIL $way: exit $status, and the named repository's change is:"
		diff "$tmp/before" "$tmp/after" || true
		cat "$tmp/log"
		red=1
	fi
	cp "$tmp/after" "$tmp/before"
done
exit "$red"
