#!/usr/bin/env bash
# The validate-sha suite: bash tests/run.sh validate-sha from the repository's root. Needs bash, jq
# and git. standard-test.yml's validate-sha job runs the whole action against this repository.
set -euo pipefail
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# validate-sha: each tests/validate-sha/<name>.json runs actions/validate-sha/run.sh before, with
# a gh on PATH that gives "answer", GitHub's recorded reply to the compare call, and records how it
# was called. A null answer means gh must not be called at all: the input is refused, or on-main
# is false. The run must exit with "exit" and print the line "says".
stub=$(mktemp -d)
cat >"$stub/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_CALLS"
jq -j '.answer.stdout' "$GH_FIXTURE"
jq -j '.answer.stderr' "$GH_FIXTURE" >&2
exit "$(jq -r '.answer.exit' "$GH_FIXTURE")"
EOF
chmod +x "$stub/gh"
for f in tests/validate-sha/*.json; do
  name=$(basename "$f" .json)
  out=$(mktemp) calls=$(mktemp)
  sha=$(jq -r '.sha' "$f")
  set +e
  SHA=$sha ON_MAIN=$(jq -r '.["on-main"]' "$f") REPO=$(jq -r '.repo' "$f") \
    GH_FIXTURE=$f GH_CALLS=$calls PATH="$stub:$PATH" \
    bash actions/validate-sha/run.sh before >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$f")
  says=$(jq -r '.says' "$f")
  want_call=$(jq -r 'if .answer == null then "" else "api repos/\(.repo)/compare/main...\(.sha)" end' "$f")
  if [ "$status" != "$want_exit" ]; then
    fail "validate-sha/$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif ! grep -qxF -- "$says" "$out"; then
    fail "validate-sha/$name" "no line '$says' in: $(tr '\n' ' ' <"$out")"
  elif [ "$(cat "$calls")" != "$want_call" ]; then
    fail "validate-sha/$name" "gh called as '$(tr '\n' ' ' <"$calls")', want '$want_call'"
  else
    pass "validate-sha/$name"
  fi
  rm -f "$out" "$calls"
done

# validate-sha after: green at the sha the checkout is at, red at any other.
repo=$(mktemp -d)
git -C "$repo" init -q
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one
at=$(git -C "$repo" rev-parse HEAD)
if (cd "$repo" && SHA=$at bash "$OLDPWD/actions/validate-sha/run.sh" after) >/dev/null 2>&1 &&
  ! (cd "$repo" && SHA=0123456789abcdef0123456789abcdef01234567 bash "$OLDPWD/actions/validate-sha/run.sh" after) >/dev/null 2>&1; then
  pass "validate-sha after: HEAD must be the sha"
else
  fail "validate-sha after: HEAD must be the sha" "green at another sha, or red at its own"
fi
rm -rf "$stub" "$repo"


echo "$fails failed"
[ "$fails" = 0 ]
