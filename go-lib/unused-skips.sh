#!/usr/bin/env bash
# The allowed-skips entries a full night never saw skip, from the records each leg's test-counts wrote.
# An entry is named when at least one leg of its system passed its package and no leg skipped its test,
# so an entry for a system or package the night did not run is not named. Its page: docs/go-nightly.md.
#
# In (environment): SKIPS_DIR, the directory the legs' go-lib-skips.json files were downloaded under, at
# any depth; it need not exist. Out: unused-skips=<JSON list of {package, test, system}> to
# $GITHUB_OUTPUT (stdout when unset), and one line per entry; exit 1 on a record that is not one.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

files=()
if [ -d "${SKIPS_DIR:-}" ]; then
  while IFS= read -r -d '' f; do files+=("$f"); done < <(find "$SKIPS_DIR" -type f -name go-lib-skips.json -print0)
fi
unused='[]'
if [ "${#files[@]}" -gt 0 ]; then
  unused=$(jq -s -c '
    if all(.[]; type == "object" and (.ran | type) == "array" and (.skipped | type) == "array") then
      ([.[].ran[]] | unique) - ([.[].skipped[]] | unique)
    else error("not a record") end' "${files[@]}") || red "go-lib: a leg's record of listed skips is not one"
fi
jq -r 'def shown: gsub("[^ -~]"; "?");
  .[] | "go-lib: listed skip did not happen: \(.package | shown) \(.test | shown) on \(.system | shown)"' <<<"$unused"
printf 'unused-skips=%s\n' "$unused" >>"${GITHUB_OUTPUT:-/dev/stdout}"
