#!/usr/bin/env bash
# docs: every relative link of the changed Markdown files (every tracked one on a whole-tree run)
# leads to a file or folder of the tree. A link with a URI scheme (a web link, a mail link, a data:
# URL) and an anchor on the same page are passed over, and so is code: a fenced block and a `span`, where `x[T](err)` is Go and no link.
# A changie source's links lead from its changelog's folder. The docs-tests packages run in the unit job, which changes orders for them; checking
# generated text against its source is not built yet. Its page: docs/go-lib.md, "Jobs" and "Failure
# messages".
#
# In (environment): BASE (the commit the change was read against; empty on a whole-tree run), WHOLE
# (true when changes answered everything), DOCS_SKIP (the caller's docs-skip, a tracked Markdown file
# a line, whose links are not read). Run from the caller's checkout.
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
# changie's sources (the files under its changesDir) are copied into its changelog, so their links
# lead from the changelog's folder, not from their own.
changie_key() { awk -v k="$1" '$1 == k ":" { v = $2; gsub(/^["\047]|["\047]$/, "", v); print v; exit }' "$2"; }
changes_dir='' changelog_dir=.
for c in .changie.yaml .changie.yml; do
  [ -f "$c" ] || continue
  changes_dir=$(changie_key changesDir "$c")
  log=$(changie_key changelogPath "$c")
  changelog_dir=$(dirname "${log:-CHANGELOG.md}")
  break
done
# prose prints a Markdown file without its code: the lines of a fenced block (``` or ~~~, closed by
# a fence of the same mark at least as long) and each code span of a line.
prose() {
  awk '
    { sub(/\r$/, ""); s = $0; sub(/^([ \t]*>)*[ \t]*/, "", s) }
    fence != "" {
      if (index(s, fence) == 1) { rest = s; gsub(substr(fence, 1, 1), "", rest); if (rest ~ /^[ \t]*$/) fence = "" }
      next
    }
    match(s, /^(```+|~~~+)/) {
      mark = substr(s, 1, RLENGTH)
      if (!(mark ~ /^`/ && index(substr(s, RLENGTH + 1), "`"))) { fence = mark; next }
    }
    { gsub(/`[^`]+`/, ""); print }
  ' "$1"
}
# docs-skip names files only: a glob or a folder would pass files nobody named.
skip=$'\n'
while IFS= read -r s; do
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  [ -n "$s" ] || continue
  if [[ $s != *[*?[]* ]] && [[ $s == *.md ]] && [ -f "$s" ] && [ "$(git ls-files -- ":(literal)$s")" = "$s" ]; then
    skip+=$s$'\n'
    echo "docs: not reading the links of $s (docs-skip)"
  else
    bad "docs: docs-skip: $s is not a tracked Markdown file: name each file, with no glob and no folder"
  fi
done <<<"${DOCS_SKIP:-}"
n=0
while IFS= read -r f; do
  [ -n "$f" ] && [ -f "$f" ] || continue
  [[ $skip != *$'\n'"$f"$'\n'* ]] || continue
  n=$((n + 1))
  dir=$(dirname "$f")
  if [ -n "$changes_dir" ] && [[ $f == "${changes_dir%/}/"* ]]; then dir=$changelog_dir; fi
  while IFS= read -r link; do
    target=${link#](}
    target=${target%)}
    target=${target%% *}
    target=${target#<}
    target=${target%>}
    case $target in '' | '#'*) continue ;; esac
    # A scheme (RFC 3986, two characters or more) makes it no relative link.
    [[ $target =~ ^[A-Za-z][A-Za-z0-9+.-]+: ]] && continue
    target=${target%%#*}
    target=${target%%\?*}
    [ -n "$target" ] || continue
    case $target in
    /*) resolved=.$target ;;
    *) resolved=$dir/$target ;;
    esac
    [ -e "$resolved" ] || bad "docs: $f: the link $target leads nowhere"
  done < <(prose "$f" | grep -o '\]([^)]*)')
done <<<"$files"
echo "docs: read the links of $n Markdown file(s)"
echo "docs: generated text against its source: not checked yet"
exit "$failed"
