#!/usr/bin/env bash
# The own-ci suite: bash tests/run.sh own-ci from the repository's root. Needs bash, jq and yq.
#
# Each tests/own-ci/<case>/ is a folder of workflow files and a case.json: "caller-jobs" (left out:
# the sweep's way, read from the verdict steps), "exit", "says", and "break": {"from", "to"}, a
# text of own-ci.sh that, replaced once, must turn the case red: the planted break.
set -euo pipefail
cd "$(dirname "$0")/../.."

command -v yq >/dev/null || { echo "FAIL own-ci: yq is not on PATH"; exit 1; }

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# judge runs case folder $1 through the script at $2 and prints nothing when its rules hold.
judge() {
  local d=$1 script=$2 out status=0 want says
  if jq -e 'has("caller-jobs")' "$d/case.json" >/dev/null; then
    out=$(CALLER_JOBS=$(jq -c '.["caller-jobs"]' "$d/case.json") WORKFLOWS_DIR=$d bash "$script" 2>&1) || status=$?
  else
    out=$(env -u CALLER_JOBS WORKFLOWS_DIR="$d" bash "$script" 2>&1) || status=$?
  fi
  want=$(jq -r '.exit // 0' "$d/case.json")
  says=$(jq -r '.says' "$d/case.json")
  if [ "$status" != "$want" ]; then
    echo "exit $status, want $want: $(tr '\n' ' ' <<<"$out")"
  elif ! grep -qF -- "$says" <<<"$out"; then
    echo "no line '$says' in: $(tr '\n' ' ' <<<"$out")"
  fi
}

script=actions/verdict/own-ci.sh
text=$(cat "$script")
broken=$(mktemp)
for d in tests/own-ci/*/; do
  d=${d%/}
  name=own-ci/$(basename "$d")
  why=$(judge "$d" "$script")
  if [ -n "$why" ]; then
    fail "$name" "$why"
    continue
  fi
  if ! jq -e 'has("break")' "$d/case.json" >/dev/null; then
    pass "$name"
    continue
  fi
  from=$(jq -r '.break.from' "$d/case.json")
  to=$(jq -r '.break.to' "$d/case.json")
  case $text in
  *"$from"*) ;;
  *)
    fail "$name" "the planted break's text is not in $script"
    continue
    ;;
  esac
  printf '%s\n' "${text%%"$from"*}$to${text#*"$from"}" >"$broken"
  red_line=$(judge "$d" "$broken")
  if [ -z "$red_line" ]; then
    fail "$name" "the planted break stays green"
  else
    pass "$name red under its break"
  fi
done
rm -f "$broken"

# The action runs the check when caller-jobs is set, and before the proof is written.
at() { awk -v t="$1" 'index($0, t) { print NR; exit }' actions/verdict/action.yml; }
check=$(at 'GITHUB_ACTION_PATH/own-ci.sh"')
proof=$(at '- name: write the proof')
if [ -n "$check" ] && [ -n "$proof" ] && [ "$check" -lt "$proof" ] && [ -n "$(at "if: inputs.caller-jobs != ''")" ]; then
  pass "the action runs own-ci before the proof"
else
  fail "the action runs own-ci before the proof" "no own-ci step ahead of 'write the proof' in action.yml"
fi

echo "$fails failed"
[ "$fails" = 0 ]
