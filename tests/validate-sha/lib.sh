#!/usr/bin/env bash
# The validate-sha suite: bash tests/run.sh validate-sha from the repository's root. Needs bash, jq
# and git. standard-test.yml's validate-sha job runs the whole action against this repository.
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# validate-sha: each tests/validate-sha/<name>.json runs actions/validate-sha/run.sh before, with
# a gh on PATH that records how it was called and answers from the case: "main" is GitHub's reply
# for refs/heads/main (go-proc's, its head 1c78c04, when the case has none), "answer" its reply to
# the compare call, and "by-name" what the compare of the name main would say, as GitHub reads it
# when a tag is named main. A null answer means gh must not be called at all: the input is
# refused, or on-main is false. "calls" lists the calls when it is not the usual two. The run must
# exit with "exit" and print the line "says".
stub=$(mktemp -d)
cat >"$stub/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_CALLS"
key=answer
case "$*" in
*/git/ref/heads/main) key=main ;;
*/compare/main...*) key=by-name ;;
esac
a=$(jq -c --arg k "$key" '.[$k] // (if $k == "main" then {exit: 0, stderr: "", stdout: "{\"ref\":\"refs/heads/main\",\"object\":{\"sha\":\"1c78c04cb6895e9fdc43118e234e2412891a9c5e\",\"type\":\"commit\"}}"} else {exit: 1, stdout: "", stderr: "gh: no answer for this call in the case\n"} end)' "$GH_FIXTURE")
jq -j '.stdout' <<<"$a"
jq -j '.stderr' <<<"$a" >&2
exit "$(jq -r '.exit' <<<"$a")"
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
  want_call=$(jq -r 'if .calls then .calls | join("\n") elif .answer == null then "" else
    "api repos/\(.repo)/git/ref/heads/main\napi repos/\(.repo)/compare/\(.mainsha // "1c78c04cb6895e9fdc43118e234e2412891a9c5e")...\(.sha)" end' "$f")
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
