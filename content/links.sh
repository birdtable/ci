#!/usr/bin/env bash
# content/links.sh: content.yml's links job. Run from the root of the repository it checks:
#
#   bash content/links.sh <lychee>
#
# Every Markdown file git tracks is read by lychee, offline: each relative link must name a file or
# folder that exists, and each #anchor a heading or anchor of the page it names. A link that starts
# with / is read from the repository's root, as GitHub reads it. lychee blocks the network, so a web
# link is left out and never checked: no run goes red because another site is down. A repository
# that tracks no Markdown is red here, never green on no input; it sets links: false instead.
set -euo pipefail

refuse() {
	echo "::error title=links::$1"
	exit 1
}

[ "$#" -eq 1 ] || refuse "usage: links.sh <lychee>"
lychee=$1
[ -x "$lychee" ] || refuse "no lychee at $lychee"

# Each path is given as ./<path>, so lychee never reads one as a URL, as standard input (-) or as an
# option; the paths come after --, which alone keeps them from being read as options too. A name
# that holds a glob character may match other files of the tree as well, which lychee then reads
# too, offline like the rest.
files=()
while IFS= read -r -d '' f; do
	files+=("./$f")
done < <(git ls-files -z -- '*.md' '*.markdown')
[ "${#files[@]}" -gt 0 ] || refuse "the repository tracks no Markdown file, so there is nothing to check: set links: false"

echo "links: ${#files[@]} Markdown files, offline"
"$lychee" --offline --include-fragments --no-progress --root-dir "$PWD" -- "${files[@]}"
