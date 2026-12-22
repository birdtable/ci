#!/usr/bin/env bash
# tests/docs/weblinks.sh: every web link of the pages answers. Run from the repository's root:
#
#   bash tests/docs/weblinks.sh <lychee>
#
# lychee follows each http and https link of SPEC.md, README.md, CHANGELOG.md and the Markdown files
# under docs/ that git tracks, with three retries, and is red when one does not answer with
# success. Relative links are content/links.sh's, offline, over every Markdown file git tracks.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"

[ "$#" -eq 1 ] || { echo "::error title=docs::usage: weblinks.sh <lychee>"; exit 1; }
lychee=$1
[ -x "$lychee" ] || { echo "::error title=docs::no lychee at $lychee"; exit 1; }

# Each path is given as ./<path> and after --, as content/links.sh gives them, so none is read as
# an option or a URL.
files=()
while IFS= read -r -d '' f; do
	files+=("./$f")
done < <(git ls-files -z -- SPEC.md README.md CHANGELOG.md 'docs/*.md')
[ "${#files[@]}" -gt 0 ] || { echo "::error title=docs::no page to read: SPEC.md, README.md, CHANGELOG.md and docs/ hold no Markdown file git tracks"; exit 1; }

echo "docs: web links of ${#files[@]} pages"
"$lychee" --no-progress --scheme https --scheme http --max-retries 3 --retry-wait-time 5 --timeout 30 -- "${files[@]}"
