#!/usr/bin/env bash
# make-lib/record.sh: the toolchain the job runs, recorded, not configured: the system, make, and on
# macOS the Xcode the runner selects, and the compilers found on PATH. When a run starts failing because
# the runner image moved, the job summary says so before a compiler error has to be read. Its page:
# docs/make-lib.md, "The toolchain".
#
# Out: the job summary ($GITHUB_STEP_SUMMARY, stdout when unset) and the log. Never red: a tool it cannot
# run is recorded as such.
set -uo pipefail

record() {
  local out
  out=$("$@" 2>&1 | head -n 3)
  # shellcheck disable=SC2016 # the backquotes are Markdown
  printf '| `%s` | %s |\n' "$*" "$(tr '\n|' '  ' <<<"${out:-(no output)}")"
}
{
  echo "### The toolchain"
  echo
  echo "| command | says |"
  echo "| --- | --- |"
  record uname -srm
  record make --version
  if [ "$(uname -s)" = Darwin ]; then
    record sw_vers -productVersion
    record xcode-select --print-path
  fi
  for tool in swift clang gcc cc; do
    command -v "$tool" >/dev/null 2>&1 && record "$tool" --version
  done
} | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
exit 0
