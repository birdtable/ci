#!/usr/bin/env bash
# tests/docs/examples.sh: every example caller in the pages is a fixture, word for word, and the
# fixture passes actionlint. Run from the repository's root:
#
#   bash tests/docs/examples.sh <actionlint> <shellcheck>
#
# An example caller is a ```yaml block of a Markdown file git tracks that holds a whole workflow: a
# top-level on: line. Its fence names the fixture it is, ```yaml caller=tests/docs/callers/<name>.yml,
# and the block is that file, byte for byte. Each fixture is some page's example, and passes
# actionlint, with the shellcheck given over each run: block and this repository's
# .github/actionlint.yaml. A block that holds a whole workflow and names no fixture is red, and so
# is a fixture no page names: a caller never goes unchecked by being left unmarked, and a fixture
# never outlives its example. Every fence is at the start of its line, so no block is missed for
# its indent. In every ```yaml block, an example caller or not, each action is pinned at a full
# commit sha with a comment, birdtable/ci's own with "# main" (pins, below).
set -euo pipefail

[ "$#" -eq 2 ] || { echo "::error title=docs::usage: examples.sh <actionlint> <shellcheck>"; exit 1; }
actionlint=$1 shellcheck=$2
[ -x "$actionlint" ] || { echo "::error title=docs::no actionlint at $actionlint"; exit 1; }
[ -x "$shellcheck" ] || { echo "::error title=docs::no shellcheck at $shellcheck"; exit 1; }

reds=0
red() {
	echo "::error title=docs::$1"
	reds=$((reds + 1))
}

# pins reads each uses: line of the block in $work/body, the ```yaml block whose fence is line $2 of
# page $1. An action is pinned at a full commit sha with a comment naming what the sha is, and an
# action of birdtable/ci at a commit of main, "# main": some repositories refuse an action at a
# branch, and Dependabot moves a pinned sha. A reusable workflow (a path under .github/workflows/)
# and a local action (./) are left alone: a caller takes birdtable/ci's workflows at @main.
pins() {
	local md=$1 line=$2 k=0 l ref
	local sha_re='^[^@[:space:]]+@[0-9a-f]{40} # [^[:space:]]' main_re='@[0-9a-f]{40} # main(,.*)?$'
	while IFS= read -r l; do
		k=$((k + 1))
		[[ $l =~ ^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*(.*)$ ]] || continue
		ref=${BASH_REMATCH[2]}
		case $ref in ./* | docker://* | */.github/workflows/*) continue ;; esac
		if ! [[ $ref =~ $sha_re ]]; then
			red "$md:$((line + k)): uses: $ref: pin an action at a full commit sha, with a comment naming what it is (# v1.2.3, # main); Dependabot moves it"
		elif [[ $ref == birdtable/ci/actions/* ]] && ! [[ $ref =~ $main_re ]]; then
			red "$md:$((line + k)): uses: $ref: an action of birdtable/ci is pinned at a commit of main, with the comment # main"
		fi
	done <"$work/body"
}

work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT
named="$work/named"
: >"$named"

n=0
while IFS= read -r -d '' md; do
	# Each ```yaml block of the file, written to a file of its own: its first line is
	# "<line>\t<info string>", the rest are the block's lines.
	rm -f "$work"/block.*
	awk -v dir="$work" '
		/^[ \t]+```/ && !b { printf "%d\tindented\n", FNR > (dir "/block." FNR); close(dir "/block." FNR); next }
		/^```/ && !b && !/^```yaml/ { b = 2; next }
		/^```yaml/ && !b { b = 1; out = dir "/block." FNR; info = substr($0, 4); printf "%d\t%s\n", FNR, info > out; next }
		b && /^```[ \t]*$/ { if (b == 1) close(out); b = 0; next }
		b == 1 { print > out }
		END { if (b == 1) { printf "\tunclosed\n" >> out } }' "$md"
	for blk in "$work"/block.*; do
		[ -e "$blk" ] || continue
		IFS=$'\t' read -r line info <"$blk"
		tail -n +2 "$blk" >"$work/body"
		case $info in
		indented)
			red "$md:$line: a fence is indented: fence a code block at the start of its line"
			continue
			;;
		esac
		if grep -q -x $'\tunclosed' < <(tail -n 1 "$blk"); then
			red "$md:$line: the \`\`\`yaml block is never closed"
			continue
		fi
		pins "$md" "$line"
		caller=
		case $info in
		yaml) ;;
		"yaml caller="*) caller=${info#yaml caller=} ;;
		*)
			red "$md:$line: the fence says '$info': a yaml block is \`\`\`yaml, or \`\`\`yaml caller=tests/docs/callers/<name>.yml"
			continue
			;;
		esac
		if [ -z "$caller" ]; then
			grep -q -E '^on:' "$work/body" &&
				red "$md:$line: this block is a whole workflow, and its fence names no fixture: \`\`\`yaml caller=tests/docs/callers/<name>.yml, a file that holds it"
			continue
		fi
		n=$((n + 1))
		if ! [[ $caller =~ ^(tests/docs/callers|examples)/[a-z0-9-]+\.yml$ ]]; then
			red "$md:$line: the fixture, $caller, is not tests/docs/callers/<name>.yml or examples/<name>.yml"
			continue
		fi
		printf '%s\n' "$caller" >>"$named"
		if ! git ls-files --error-unmatch -- "$caller" >/dev/null 2>&1; then
			red "$md:$line: the fixture, $caller, is not a file git tracks"
			continue
		fi
		if ! cmp -s "$work/body" "$caller"; then
			red "$md:$line: the example is not $caller, byte for byte: $(diff "$work/body" "$caller" | grep -c '^[<>]') lines differ"
		fi
	done
done < <(git ls-files -z -- '*.md')

while IFS= read -r f; do
	grep -q -x -F -- "$f" "$named" || red "$f: no page's example names this fixture"
done < <(git ls-files -- 'tests/docs/callers/*')

live=()
while IFS= read -r f; do
	[ -f "$f" ] && live+=("$f")
done < <(sort -u "$named")
if [ "${#live[@]}" -gt 0 ]; then
	# The shellcheck given is the one run, never one found on PATH, and pyflakes is not run: no
	# run: block of an example is Python.
	config=(-shellcheck "$shellcheck" -pyflakes=)
	[ -f .github/actionlint.yaml ] && config+=(-config-file .github/actionlint.yaml)
	if ! "$actionlint" "${config[@]}" "${live[@]}"; then
		red "actionlint finds the lines above in the example callers"
	fi
fi

if [ "$reds" -gt 0 ]; then
	echo "docs: examples: $reds red"
	exit 1
fi
echo "docs: examples: $n example callers, each a fixture that passes actionlint"
