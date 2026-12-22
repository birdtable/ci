#!/usr/bin/env bash
# tests/docs/units.sh: each workflow and action names its doc page, and each unit's page documents
# exactly its inputs and outputs. Run from the repository's root:
#
#   bash tests/docs/units.sh <yq>
#
# Every workflow (.github/workflows/*.yml) and every action (actions/**/action.yml) git tracks
# names one page in its header, the comment block it opens with, as "Its page: docs/<page>.md"
# (SPEC.md for a file the spec describes); the page must be a Markdown file git tracks.
#
# A unit is an action, or a workflow with a workflow_call trigger. Its page's "## Inputs" and
# "## Outputs" sections document its keys as the first cell of a table row: `name`, or `a`, `b` for
# two. A nested action (actions/setup-go-lib/save) documents its keys on its page with its folder's
# name after each, `saved` (save). Each key of a unit is documented on its page, in the section of
# its kind, and the page documents no key that none of the units naming it has. yq reads the YAML.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"

[ "$#" -eq 1 ] || { echo "::error title=docs::usage: units.sh <yq>"; exit 1; }
yq=$1
[ -x "$yq" ] || { echo "::error title=docs::no yq at $yq"; exit 1; }

reds=0
red() {
	echo "::error title=docs::$1"
	reds=$((reds + 1))
}

work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

# page_of <file>: sets page to the page its header names, or to nothing (and red) when it names
# none, or several.
page_of() {
	local pages n
	page=
	pages=$(awk '!/^#/ { exit } { sub(/^# ?/, ""); printf "%s ", $0 }' "$1" |
		grep -o -E 'Its page: [A-Za-z0-9._/-]+\.md' | awk '{ print $3 }' | sort -u) || true
	n=$(printf '%s' "$pages" | grep -c . || true)
	if [ "$n" -ne 1 ]; then
		red "$1: its header names $n pages, not one: say \"Its page: docs/<page>.md\" in the comment it opens with"
		return
	fi
	case $pages in
	docs/*.md | SPEC.md) ;;
	*)
		red "$1: its page, $pages, is not docs/<page>.md or SPEC.md"
		return
		;;
	esac
	if ! git ls-files --error-unmatch -- "$pages" >/dev/null 2>&1; then
		red "$1: its page, $pages, is not a file git tracks"
		return
	fi
	page=$pages
}

# keys <file> <expression>: the keys of the map the yq expression reads, one per line.
keys() {
	"$yq" -r "($2) // {} | keys | .[]" "$1"
}

units=0
while IFS= read -r -d '' f; do
	page_of "$f"
	[ -n "$page" ] || continue
	case $f in
	.github/workflows/*)
		[ "$("$yq" -r '(.on | tag) == "!!map" and (.on | has("workflow_call"))' "$f")" = true ] || continue
		inputs=.on.workflow_call.inputs outputs=.on.workflow_call.outputs tag=
		;;
	*)
		# A case pattern's * matches a /, so the depth is counted: actions/<name>/action.yml is an
		# action, and anything deeper a nested one.
		inputs=.inputs outputs=.outputs tag=
		slashes=${f//[^\/]/}
		[ "${#slashes}" -eq 2 ] || tag=" ($(basename "$(dirname "$f")"))"
		;;
	esac
	units=$((units + 1))
	slot="$work/$(printf '%s' "$page" | tr '/' '_')"
	printf '%s\n' "$page" >"$slot.page"
	keys "$f" "$inputs" | awk -v t="$tag" -v f="$f" '{ print $0 t "\t" f }' >>"$slot.Inputs"
	keys "$f" "$outputs" | awk -v t="$tag" -v f="$f" '{ print $0 t "\t" f }' >>"$slot.Outputs"
done < <(git ls-files -z -- '.github/workflows/*.yml' '.github/workflows/*.yaml' 'actions/*action.yml' 'actions/*action.yaml')

[ "$units" -gt 0 ] || red "no unit found: no action, and no workflow with a workflow_call trigger"

for p in "$work"/*.page; do
	[ -e "$p" ] || continue
	page=$(cat "$p")
	slot=${p%.page}
	for kind in Inputs Outputs; do
		touch "$slot.$kind"
		# The keys the page documents in this section: every `name` of each row's first cell,
		# with the ` (folder)` that follows it, if any.
		awk -v k="## $kind" '
			$0 == k { s = 1; next }
			/^##? / { s = 0 }
			s && /^\|/ && !/^\| *-/ {
				split($0, c, "|"); cell = c[2]
				while (match(cell, /`[^`]+`( \([a-z0-9-]+\))?/)) {
					m = substr(cell, RSTART, RLENGTH); cell = substr(cell, RSTART + RLENGTH)
					gsub(/`/, "", m); print m
				}
			}' "$page" | sort -u >"$slot.$kind.doc"
		cut -f1 "$slot.$kind" | sort -u >"$slot.$kind.yaml"
		word=$(printf '%s' "$kind" | tr 'IO' 'io')
		word=${word%s}
		while IFS= read -r key; do
			owner=$(awk -F'\t' -v k="$key" '$1 == k { print $2; exit }' "$slot.$kind")
			red "$owner: its $word \`$key\` is not in $page's \"## $kind\""
		done < <(comm -23 "$slot.$kind.yaml" "$slot.$kind.doc")
		while IFS= read -r key; do
			red "$page: its \"## $kind\" documents \`$key\`, which no unit naming the page has as an $word"
		done < <(comm -13 "$slot.$kind.yaml" "$slot.$kind.doc")
	done
done

if [ "$reds" -gt 0 ]; then
	echo "docs: units: $reds red"
	exit 1
fi
echo "docs: units: $units units, each key on its page, each file naming its page"
