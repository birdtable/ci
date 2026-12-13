#!/usr/bin/env bash
# make-lib/plan.sh: make-lib.yml's plan, the target rows that run, split by system, and the list of jobs
# changes ordered skipped, which gate's verdict reads. A row runs on any change to code (changes' skip
# false, which every push and every run changes cannot narrow is), and when a changed file matches one
# of its paths (its whole-tree check, target:<n>), code or not.
#
# macos-max-parallel: a run holds at most that many macOS runners at once. strategy.max-parallel bounds
# one job, so the macOS rows run in target-macos alone (target's steps word for word, which
# make-lib/rules.sh holds), capped at max-parallel, and the other rows in target, uncapped. No other job
# runs on macOS, so one job's cap is the run's.
#
# In (environment): SKIP (changes' skip), CHECKS (changes' checks, an object of check -> true/false),
# TARGETS (the setting, checked by settings.sh), MACOS_MAX_PARALLEL. Out ($GITHUB_OUTPUT, stdout when
# unset): targets-by-os ({macos, other}, each a list of {name, target, runner, minutes}), target and
# target-macos (true or false), max-parallel, skipped (a JSON list), and one line of them in the log.
set -euo pipefail
# shellcheck source=make-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

case ${SKIP:-} in true | false) ;; *) red "changes gave skip '${SKIP:-}', not true or false" ;; esac
[ -n "${CHECKS:-}" ] || CHECKS='{}'
[[ ${MACOS_MAX_PARALLEL:-2} =~ ^[1-9][0-9]*$ ]] ||
  red "macos-max-parallel is '${MACOS_MAX_PARALLEL:-}', which is not a whole number of 1 or more"
rows=$(make_rows "${TARGETS:-[]}") || red "targets is not a list of rows: settings.sh refuses it"
by_os=$(jq -c --argjson code "$([ "$SKIP" = false ] && echo true || echo false)" --argjson checks "$CHECKS" '
  [.[] | select($code or $checks[.check] == true) | {name, target, runner, minutes, macos}]
  | {macos: [.[] | select(.macos) | del(.macos)], other: [.[] | select(.macos | not) | del(.macos)]}' <<<"$rows")
target=$(jq -r '.other != []' <<<"$by_os")
target_macos=$(jq -r '.macos != []' <<<"$by_os")
skipped=$(jq -cn --arg t "$target" --arg m "$target_macos" \
  '[if $t == "false" then "target" else empty end, if $m == "false" then "target-macos" else empty end]')
{
  echo "targets-by-os=$by_os"
  echo "target=$target"
  echo "target-macos=$target_macos"
  echo "max-parallel=${MACOS_MAX_PARALLEL:-2}"
  echo "skipped=$skipped"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "make-lib: $(jq -r '[.other[], .macos[] | "\(.name) on \(.runner)"] | if . == [] then "no target row runs" else join(", ") end' <<<"$by_os"); macOS at most ${MACOS_MAX_PARALLEL:-2} at once"
