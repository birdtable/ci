#!/usr/bin/env bash
# The night's runners, go-nightly.yml's: every runner of os-pr and then os-extra, once each, in that order, and
# whether this run takes the Intel legs (the os-report job). Those are reports and hold the organization's Macs,
# so a schedule takes them on one day of the week, by the UTC date, and any other event only when asked. Its
# page: docs/go-nightly.md, "The Intel legs".
#
# In (environment): OS_PR and OS_EXTRA (JSON lists), INTEL_DAY (sunday to saturday, or every), INTEL_NOW (true
# takes them whatever the event and the day), EVENT (github.event_name; a canary's call gives
# workflow_dispatch), RACE (the setting: all also races each runner) and TODAY (the day's name in lower case,
# else the UTC date's) and MOVED (moved.sh's answer: every takes none on an unmoved main, whose next night
# comes soon; a named day, which comes once a week, takes them).
# Out ($GITHUB_OUTPUT): os, the runners the run tests on: a run with no Intel legs leaves the Intel runners out,
# unless race is all; and intel, true when the run takes the Intel legs.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

day=${INTEL_DAY:-sunday}
case $day in
sunday | monday | tuesday | wednesday | thursday | friday | saturday | every) ;;
*) red "go-nightly: intel-day is '$day', which is not a day from sunday to saturday, in lower case, or every" ;;
esac
today=${TODAY:-$(LC_ALL=C date -u +%A | tr '[:upper:]' '[:lower:]')}
intel=false
if [ "${INTEL_NOW:-false}" = true ]; then
  intel=true
elif [ "${EVENT:-}" = schedule ] && { [ "$day" = "$today" ] || { [ "$day" = every ] && [ "${MOVED:-true}" = true ]; }; }; then
  intel=true
fi

os=$(jq -n -c --argjson a "${OS_PR:-[]}" --argjson b "${OS_EXTRA:-[]}" \
  'reduce ($a + $b)[] as $r ([]; if index([$r]) then . else . + [$r] end)')
if [ "$intel" != true ]; then
  left=''
  while IFS= read -r r; do
    if [ -n "$r" ] && is_intel_macos "$r"; then left="$left${left:+ }$r"; fi
  done < <(jq -r '.[]' <<<"$os" | tr -d '\r')
  if [ -n "$left" ]; then
    when="on ${day}'s schedule"
    [ "$day" != every ] || when='on each schedule of a moved main'
    line="os: the Intel legs of $left are left out of this run: they run $when (UTC, intel-day), or with intel-now"
    echo "go-lib: $line"
    summary "$line"
    [ "${RACE:-linux}" = all ] || os=$(jq -c --arg left "$left" '. - ($left | split(" "))' <<<"$os")
  fi
fi
echo "go-lib: runners $os"
out os "$os"
out intel "$intel"
