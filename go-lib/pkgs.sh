#!/usr/bin/env bash
# The packages one job of a domain runs over, as CI_PKGS: space-separated ./path entries, repo-relative,
# or empty for the whole of each module. Its page: docs/go-lib.md, "Variables each job hands to the
# repository's task".
#
# In (environment): DOMAIN; DOMAIN_PKGS, the changes action's domain-pkgs output (a JSON object of
# domain -> its reached packages); DOMAINS_FILE; MODULES (JSON list). Run from the caller's checkout.
# A domain with reached packages runs those. A domain changes names with none (a whole-tree run, or
# static over every domain when the lint settings changed) runs every package the domains file places
# in it, read with go list; the domain "all" (no domains file) runs the whole of each module.
# Out: CI_PKGS on stdout.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

reached=$(jq -r --arg d "${DOMAIN:-}" '.[$d] // ""' <<<"${DOMAIN_PKGS:-{\}}" | tr -d '\r')
if [ -n "$reached" ]; then
  printf '%s\n' "$reached"
  exit 0
fi
if [ "${DOMAIN:-all}" = all ] || [ ! -f "${DOMAINS_FILE:-.github/ci/domains.txt}" ]; then
  printf '\n'
  exit 0
fi

# Every package of each module, repo-relative, then the domains file's longest matching path.
all=''
while IFS= read -r m; do
  [ -n "$m" ] || continue
  while IFS= read -r p; do
    p=${p%$'\r'}
    [ -n "$p" ] || continue
    if [ "$m" = . ]; then all="$all$p$nl"; elif [ "$p" = . ]; then all="$all$m$nl"; else all="$all$m/${p#./}$nl"; fi
  # Import paths, less the module path: no file system path, so no drive letters on Windows. (No
  # comment inside the process substitution: bash 3.2 reads an apostrophe there as a quote.)
  done < <(
    cd "$m"
    mod=$(go list -m -f '{{.Path}}' | tr -d '\r')
    go list ./... | tr -d '\r' | while IFS= read -r ip; do
      rel=${ip#"$mod"}
      rel=${rel#/}
      printf '%s\n' "${rel:-.}"
    done
  )
done < <(json_lines "${MODULES:-[\".\"]}")

printf '%s' "$all" | awk -v want="$DOMAIN" -v file="${DOMAINS_FILE:-.github/ci/domains.txt}" '
  BEGIN {
    n = 0
    while ((getline line < file) > 0) {
      sub(/\r$/, "", line)
      if (line ~ /^[ \t]*(#|$)/) continue
      split(line, f, /[ \t]+/)
      name[n] = f[1]; path[n] = f[2]; n++
    }
  }
  {
    d = $0; best = -1; found = ""
    for (i = 0; i < n; i++) {
      p = path[i]; score = -1
      if (p == "...") score = 0
      else if (p ~ /\/\.\.\.$/) { p0 = substr(p, 1, length(p) - 4); if (d == p0 || index(d, p0 "/") == 1) score = 2 * length(p0) }
      else if (d == p) score = 2 * length(p) + 1
      if (score > best) { best = score; found = name[i] }
    }
    if (found == want) printf "%s%s", (out++ ? " " : ""), (d == "." ? "." : "./" d)
  }
  END { printf "\n" }'
