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
# VALIDATE (the validate setting), VALIDATE_MINUTES (the validate-minutes setting, a whole number from 1
# to 90, 30 when unset), EXTRA_CHECKS (the setting, checked by extra.sh) and CHECKS (changes'
# checks, an object of check -> true/false). Out ($GITHUB_OUTPUT, stdout when unset): validate, links,
# secrets, extra-check (true or false), extra (a JSON list of {task, runner, minutes, job-minutes}, and artifact and
# artifact-name for an entry that hands out a folder, input-artifact and input-sha256 for one that takes a
# file: content/artifact.sh) and skipped (a
# JSON list), js-check (true or false) and js (a JSON list of {leg, name, dir, command, minutes}: content/js.sh,
# read from JS, the js setting), and one line of them in the log.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"
# shellcheck source=content/artifact.sh
. "$(dirname "${BASH_SOURCE[0]}")/artifact.sh"

if [ -z "${VALIDATE//[[:space:]]/}" ]; then
  echo "::error title=content::the validate setting is empty: name the command that validates the repository"
  exit 1
fi
# Digits alone, then the range: a number input can arrive as 30.5 or 1e1.
minutes=${VALIDATE_MINUTES-30}
if ! { [[ $minutes =~ ^[0-9]+$ ]] && [ "$minutes" -ge 1 ] && [ "$minutes" -le 90 ]; }; then
  echo "::error title=content::validate-minutes is '$minutes', which is not a whole number from 1 to 90"
  exit 1
fi
case ${SKIP:-} in true | false) ;; *) echo "::error title=content::changes gave skip '${SKIP:-}', not true or false"; exit 1 ;; esac
[ -n "${CHECKS:-}" ] || CHECKS='{}'
on() { [ "$SKIP" = false ] && [ "$1" = true ] && echo true || echo false; }
validate=$(on true) links=$(on "${LINKS:-}")
secrets=false
extra=$(extra_checks "$(artifact_less "${EXTRA_CHECKS:-[]}")" |
  jq -c --argjson set "${EXTRA_CHECKS:-[]}" --argjson code "$([ "$SKIP" = false ] && echo true || echo false)" --argjson checks "${CHECKS:-}" "$artifact_jq"'[.[]
    | select(if .paths == [] then $code else $checks["extra-check:" + .task] != false end)
    | . as $row | {task, run, runner, minutes, "job-minutes", go, node}
      + ([$set[] | objects | select(has("artifact") and (.task // .run) == $row.task)
        | {artifact, "artifact-name": artifact_name($row.task; $row.runner)}] | add // {})
      + ([$set[] | objects | select(has("input-artifact") and (.task // .run) == $row.task)
        | {"input-artifact", "input-sha256"}] | add // {})]')
extra_check=$(jq -r 'length > 0' <<<"$extra")
[ "${SECRETS:-}" = true ] && secrets=true
# js: the legs of the js setting that changes switched on, none when the setting is off or only non-code files changed.
# shellcheck source=content/js.sh
. "$(dirname "${BASH_SOURCE[0]}")/js.sh"
js=$(js_legs "${JS:-}" "$SKIP" "$CHECKS")
js_check=$(jq -r 'length > 0' <<<"$js")
skipped=$(jq -cn --arg v "$validate" --arg l "$links" --arg s "$secrets" --arg e "$extra_check" --arg j "$js_check" \
  '[if $v == "false" then "validate" else empty end, if $l == "false" then "links" else empty end, if $s == "false" then "secrets" else empty end, if $e == "false" then "extra-check" else empty end, if $j == "false" then "js" else empty end]')
{
  echo "validate=$validate"
  echo "links=$links"
  echo "secrets=$secrets"
  echo "extra-check=$extra_check"
  echo "extra=$extra"
  echo "js-check=$js_check"
  echo "js=$js"
  echo "skipped=$skipped"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "content: validate $validate, links $links, secrets $secrets, extra-check $extra_check, js $js_check"
