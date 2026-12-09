#!/usr/bin/env bash
# content/plan.sh: content.yml's plan, one switch for each job and the list of jobs changes ordered
# skipped, which gate's verdict reads. validate and links run unless only non-code files changed,
# links unless its setting is off. secrets runs on every change, never skipped by selection: a
# secret can sit in a CHANGELOG, a .changes entry or an image as well as anywhere else, so only
# secrets-range turns it off.
#
# In (environment): SKIP (changes' skip), LINKS, SECRETS (the settings links and secrets-range),
# VALIDATE (the validate setting). Out ($GITHUB_OUTPUT, stdout when unset): validate, links, secrets
# (true or false) and skipped (a JSON list), and one line of them in the log.
set -euo pipefail

if [ -z "${VALIDATE//[[:space:]]/}" ]; then
  echo "::error title=content::the validate setting is empty: name the command that validates the repository"
  exit 1
fi
case ${SKIP:-} in true | false) ;; *) echo "::error title=content::changes gave skip '${SKIP:-}', not true or false"; exit 1 ;; esac
on() { [ "$SKIP" = false ] && [ "$1" = true ] && echo true || echo false; }
validate=$(on true) links=$(on "${LINKS:-}")
secrets=false
[ "${SECRETS:-}" = true ] && secrets=true
skipped=$(jq -cn --arg v "$validate" --arg l "$links" --arg s "$secrets" \
  '[if $v == "false" then "validate" else empty end, if $l == "false" then "links" else empty end, if $s == "false" then "secrets" else empty end]')
{
  echo "validate=$validate"
  echo "links=$links"
  echo "secrets=$secrets"
  echo "skipped=$skipped"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "content: validate $validate, links $links, secrets $secrets"
