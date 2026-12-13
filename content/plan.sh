#!/usr/bin/env bash
# content/plan.sh: content.yml's plan, one switch for each job and the list of jobs changes ordered
# skipped, which gate's verdict reads. validate and links run unless only non-code files changed,
# links unless its setting is off. secrets runs on every change, never skipped by selection: a
# secret can sit in a CHANGELOG, a .changes entry or an image as well as anywhere else, so only
# secrets-range turns it off. extra-check is the repository's own tasks (extra-checks): an entry
# without paths runs when validate does, one with paths when changes switched its check
# "extra-check:<task>" on (a changed file matched, or the run is not narrowed), code or not.
#
# In (environment): SKIP (changes' skip), LINKS, SECRETS (the settings links and secrets-range),
# VALIDATE (the validate setting), EXTRA_CHECKS (the setting, checked by extra.sh) and CHECKS (changes'
# checks, an object of check -> true/false). Out ($GITHUB_OUTPUT, stdout when unset): validate, links,
# secrets, extra-check (true or false), extra (a JSON list of {task, runner, minutes}) and skipped (a
# JSON list), and one line of them in the log.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

if [ -z "${VALIDATE//[[:space:]]/}" ]; then
  echo "::error title=content::the validate setting is empty: name the command that validates the repository"
  exit 1
fi
case ${SKIP:-} in true | false) ;; *) echo "::error title=content::changes gave skip '${SKIP:-}', not true or false"; exit 1 ;; esac
[ -n "${CHECKS:-}" ] || CHECKS='{}'
on() { [ "$SKIP" = false ] && [ "$1" = true ] && echo true || echo false; }
validate=$(on true) links=$(on "${LINKS:-}")
secrets=false
extra=$(extra_checks "${EXTRA_CHECKS:-[]}" |
  jq -c --argjson code "$([ "$SKIP" = false ] && echo true || echo false)" --argjson checks "${CHECKS:-}" '[.[]
    | select(if .paths == [] then $code else $checks["extra-check:" + .task] != false end)
    | {task, run, runner, minutes, go, node}]')
extra_check=$(jq -r 'length > 0' <<<"$extra")
[ "${SECRETS:-}" = true ] && secrets=true
skipped=$(jq -cn --arg v "$validate" --arg l "$links" --arg s "$secrets" --arg e "$extra_check" \
  '[if $v == "false" then "validate" else empty end, if $l == "false" then "links" else empty end, if $s == "false" then "secrets" else empty end, if $e == "false" then "extra-check" else empty end]')
{
  echo "validate=$validate"
  echo "links=$links"
  echo "secrets=$secrets"
  echo "extra-check=$extra_check"
  echo "extra=$extra"
  echo "skipped=$skipped"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "content: validate $validate, links $links, secrets $secrets, extra-check $extra_check"
