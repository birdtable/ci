#!/usr/bin/env bash
# gragas: the repository's rule checks, as its .gragas/pin.yaml names them, run once per call by the
# first static job. gragas: advisory lists the findings and the step's red does not fail the job;
# blocking fails it. A repository that pins no gragas has nothing to run: advisory says so and
# passes, blocking is red. Its page: docs/go-lib.md, "Settings" and "Failure messages". The steps
# are go-run's test.yml's: gragas reads its rulebook through the git its settings file names.
#
# The lint plugins the repository names in .gragas/plugins, one "<name>@<version> sha256:<digest>" a
# line, are added from the gragas module it pins (tools/gragas.mod) and approved at that digest before
# the check. golangci-lint's is the one plugin go-lib can give a tool: the golangci-lint that
# tools/golangci-lint.mod pins.
#
# In (environment): GRAGAS (advisory or blocking), BASE_BRANCH (the repository's default branch, which
# gragas's counts are held against), HOME. Run from the caller's checkout.
# Out: gragas's own lines, and exit 1 when it finds or cannot run.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if ! gragas=$(tool gragas ''); then
  [ "${GRAGAS:-advisory}" = blocking ] &&
    red "static: gragas: gragas is blocking, and the repository pins no gragas (tools.lock or tools/gragas.mod)"
  echo "static: gragas: the repository pins no gragas, so there is nothing to run"
  exit 0
fi
mkdir -p "$HOME/.config/gragas"
settings=$HOME/.config/gragas/settings.yaml
printf 'version: 1\nprograms:\n  git: %s\n' "$(command -v git)" >"$settings"
plugins=()
if [ -f .gragas/plugins ]; then
  while read -r plugin digest rest || [ -n "$plugin" ]; do
    case $plugin in '' | '#'*) continue ;; esac
    [[ $plugin =~ ^golangci-lint@[0-9]+\.[0-9]+\.[0-9]+$ && $digest =~ ^sha256:[0-9a-f]{64}$ && -z $rest ]] ||
      red "static: gragas: .gragas/plugins: want 'golangci-lint@<version> sha256:<digest>', got '$plugin $digest $rest'"
    plugins+=("$plugin $digest")
  done <.gragas/plugins
fi
if [ "${#plugins[@]}" -gt 0 ]; then
  [ -f tools/gragas.mod ] && [ -f tools/golangci-lint.mod ] ||
    red "static: gragas: .gragas/plugins needs gragas pinned in tools/gragas.mod and golangci-lint in tools/golangci-lint.mod"
  go mod download -modfile=tools/gragas.mod github.com/birdtable/gragas ||
    red "static: gragas: the pinned gragas module could not be downloaded: the error is above"
  src=$(go list -modfile=tools/gragas.mod -m -f '{{.Dir}}' github.com/birdtable/gragas)
  lint=$(CGO_ENABLED=0 go tool -modfile=tools/golangci-lint.mod -n golangci-lint) ||
    red "static: gragas: golangci-lint could not be built: the error is above"
  version=$(go list -modfile=tools/golangci-lint.mod -m -f '{{.Version}}' github.com/golangci/golangci-lint/v2)
  printf 'tool-paths:\n  %s:\n    golangci-lint@%s: %s\n' "$(pwd -P)" "${version#v}" "$lint" >>"$settings"
fi
if [ -n "${BASE_BRANCH:-}" ] && git rev-parse -q --verify "refs/remotes/origin/$BASE_BRANCH" >/dev/null 2>&1; then
  export GRAGAS_BASE_REF="origin/$BASE_BRANCH"
fi
# shellcheck disable=SC2086 # gragas is a command and its arguments
$gragas fetch --apply || red "static: gragas: gragas fetch failed"
for entry in ${plugins[@]+"${plugins[@]}"}; do
  read -r plugin digest <<<"$entry"
  dir=$src/plugins/${plugin%@*}/${plugin#*@}
  [ -d "$dir" ] || red "static: gragas: the pinned gragas ships no plugin $plugin"
  # shellcheck disable=SC2086
  $gragas plugin add "$dir" --apply || red "static: gragas: $plugin could not be added: the error is above"
  # shellcheck disable=SC2086
  $gragas plugin approve "$plugin" --digest "$digest" --apply ||
    red "static: gragas: $plugin could not be approved: the error is above"
done
# shellcheck disable=SC2086
$gragas check --plain || red "static: gragas: the findings are above (gragas: ${GRAGAS:-advisory})"
