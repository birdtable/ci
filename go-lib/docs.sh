#!/usr/bin/env bash
# docs: every relative link of the changed Markdown files (every tracked one on a whole-tree run)
# leads to a file or folder of the tree. A web link, a mail link and an anchor on the same page are
# passed over. The docs-tests packages run in the unit job, which changes orders for them; checking
# generated text against its source is not built yet. Its page: docs/go-lib.md, "Jobs" and "Failure
# messages".
#
# In (environment): BASE (the commit the change was read against; empty on a whole-tree run), WHOLE
# (true when changes answered everything). Run from the caller's checkout.
# Out: "docs: <file>: the link <target> leads nowhere" per broken link, and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

base=${BASE:-}
if [ "${WHOLE:-false}" = true ] || ! [[ $base =~ ^[0-9a-f]{40}$ ]] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  files=$(git ls-files -- '*.md')
else
  files=$(git diff --name-only --diff-filter=ACMR "$base" HEAD -- '*.md')
fi
n=0
while IFS= read -r f; do
  [ -n "$f" ] && [ -f "$f" ] || continue
  n=$((n + 1))
  dir=$(dirname "$f")
  while IFS= read -r link; do
    target=${link#](}
    target=${target%)}
    target=${target%% *}
    target=${target#<}
    target=${target%>}
    case $target in '' | '#'* | *://* | mailto:*) continue ;; esac
    target=${target%%#*}
    target=${target%%\?*}
    [ -n "$target" ] || continue
    case $target in
    /*) resolved=.$target ;;
    *) resolved=$dir/$target ;;
    esac
    [ -e "$resolved" ] || bad "docs: $f: the link $target leads nowhere"
  done < <(grep -o '\]([^)]*)' "$f" | tr -d '\r')
done <<<"$files"
echo "docs: read the links of $n Markdown file(s)"
echo "docs: generated text against its source: not checked yet"
exit "$failed"
