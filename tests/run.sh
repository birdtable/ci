#!/usr/bin/env bash
# The fixtures of this repository's actions: `bash tests/run.sh` runs every suite, `bash tests/run.sh
# changes` one, `bash tests/run.sh changes <case>` one case. `bash tests/run.sh go-lib 1/2` runs one of
# two shares of a suite that tests/cases.sh runs. Each suite is tests/<suite>/lib.sh, which
# runs its cases and exits non-zero when one is red. No framework: a case is a bash file.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=/dev/null
. "$root/tests/git-env.sh"
suites=()
if [ "$#" -gt 0 ]; then
	suites=("$1")
	shift
else
	for d in "$root"/tests/*/; do
		[ -f "$d/lib.sh" ] && suites+=("$(basename "$d")")
	done
fi
[ "${#suites[@]}" -gt 0 ] || { echo "tests: no suite found" >&2; exit 1; }

red=0
for s in "${suites[@]}"; do
	[ -f "$root/tests/$s/lib.sh" ] || { echo "tests: no suite $s" >&2; exit 1; }
	echo "== $s"
	status=0
	bash "$root/tests/$s/lib.sh" "$@" || status=$?
	[ "$status" -eq 0 ] || red=1
done
if [ "$red" -ne 0 ]; then
	echo "tests: red"
	exit 1
fi
echo "tests: green"
