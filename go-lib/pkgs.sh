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
# PLANNED: a job split planned (split.sh) holds its packages already, and runs those.
# MAP=true is split.sh's: every package of each module, one "<domain> <./path>" line each, the domain
# the domains file's longest matching path gives it (none when no path matches; "all" with no domains
# file). go list reads GOOS from the environment, so the planner lists another system's packages.
# Out: CI_PKGS on stdout.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [ -n "${PLANNED:-}" ]; then
  printf '%s\n' "$PLANNED"
  exit 0
fi
map=${MAP:-false}
reached=''
[ "$map" = true ] || reached=$(jq -r --arg d "${DOMAIN:-}" '.[$d] // ""' <<<"${DOMAIN_PKGS:-{\}}" | tr -d '\r')
if [ -n "$reached" ]; then
  printf '%s\n' "$reached"
  exit 0
fi
if [ "$map" != true ] && { [ "${DOMAIN:-all}" = all ] || [ ! -f "${DOMAINS_FILE:-.github/ci/domains.txt}" ]; }; then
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

if [ "$map" = true ]; then
  printf '%s' "$all" | longest_match "${DOMAINS_FILE:-.github/ci/domains.txt}" |
    awk -F '\t' -v none="$([ -f "${DOMAINS_FILE:-.github/ci/domains.txt}" ] || echo all)" \
      '{ name = $1; if (none != "") name = none; print name "\t" ($2 == "." ? "." : "./" $2) }'
  exit 0
fi
printf '%s' "$all" | longest_match "${DOMAINS_FILE:-.github/ci/domains.txt}" |
  awk -F '\t' -v want="$DOMAIN" '$1 == want { printf "%s%s", (out++ ? " " : ""), ($2 == "." ? "." : "./" $2) } END { printf "\n" }'
