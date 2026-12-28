#!/usr/bin/env bash
# The fetch-limit suite: bash tests/run.sh fetch-limit from the repository's root. Two halves of
# docs/presets.md, "A fetch that stalls":
#   the rule    tests/fetch-limit/check.sh, green on this tree and red on copies of it with one thing changed
#   the limit   git itself against a server on this machine that stalls (tests/fetch-limit/server.pl), with
#               the environment go-lib.yml sets. Only the time is the test's own, 2 s for 60, so it ends in
#               seconds. Without the workflow's lines the same git still waits when it is stopped.
# Needs git, jq, perl, timeout and yq: YQ, or yq on PATH. A tool that is missing is a failure.
set -euo pipefail
cd "$(dirname "$0")/../.."
here=$PWD
# shellcheck source=/dev/null
. tests/git-env.sh

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

export YQ=${YQ:-yq}
for tool in git jq perl timeout "$YQ"; do
  command -v "$tool" >/dev/null || { echo "FAIL fetch-limit/tools: no $tool"; exit 1; }
done

scratch=$(mktemp -d)
server=
stop() { # the server, by its pid: a number over 1, or nothing is signalled
  if [[ $server =~ ^[0-9]+$ ]] && [ "$server" -gt 1 ]; then kill "$server" 2>/dev/null || true; fi
  server=
}
trap 'stop; rm -rf "${scratch:?}"' EXIT

# ---- The rule ----------------------------------------------------------------------------------

# The tree as it is. At least 10 files hold a checkout: a rule that finds none would pass anything.
status=0
out=$(bash tests/fetch-limit/check.sh "$here" 2>&1) || status=$?
files=$(sed -n 's/^fetch-limit: [0-9]* checkouts in \([0-9]*\) files, each under the limit$/\1/p' <<<"$out")
if [ "$status" -eq 0 ] && [ "${files:-0}" -ge 10 ]; then
  pass "this tree: $out"
else
  fail "this tree" "exit $status, ${files:-no} files, want 0 and at least 10: $out"
fi

n=0
# planted <case> <file> <perl program over the whole file> <text the rule must say, or none: it stays green>
planted() {
  local r d out status=0
  n=$((n + 1))
  r=$scratch/r$n
  mkdir -p "$r/.github"
  cp -R .github/workflows "$r/.github/"
  for d in actions go-lib public-text; do cp -R "$d" "$r/"; done
  perl -0777 -pi -e "$3" "$r/$2"
  if cmp -s "$2" "$r/$2"; then
    fail "$1" "the planted change changed nothing in $2"
    return
  fi
  out=$(bash tests/fetch-limit/check.sh "$r" 2>&1) || status=$?
  if [ -z "$4" ]; then
    if [ "$status" -eq 0 ]; then pass "green: $1"; else fail "$1" "exit $status, want 0: $out"; fi
  elif [ "$status" -eq 1 ] && grep -qF -- "$4" <<<"$out"; then
    pass "red: $1"
  else
    fail "$1" "exit $status, want 1 and '$4': $out"
  fi
}
w=.github/workflows
planted "a workflow without the limit" $w/content.yml 's/\n  GIT_HTTP_LOW_SPEED_LIMIT: 1000//' \
  "$w/content.yml: the top-level env: GIT_HTTP_LOW_SPEED_LIMIT is not set, not 1000"
planted "a workflow without the time" $w/go-lib.yml 's/\n  GIT_HTTP_LOW_SPEED_TIME: 60//' \
  "$w/go-lib.yml: the top-level env: GIT_HTTP_LOW_SPEED_TIME is not set, not 60"
planted "a workflow with another time" $w/tag-push.yml 's/LOW_SPEED_TIME: 60/LOW_SPEED_TIME: 6/' \
  "$w/tag-push.yml: the top-level env: GIT_HTTP_LOW_SPEED_TIME is 6, not 60"
# shellcheck disable=SC2016 # perl's text
planted "a new checkout in a workflow that had none" $w/sticky-comment.yml \
  's/\z/\n  new:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: "Actions\/Checkout\@main"\n/' \
  "$w/sticky-comment.yml: the top-level env: GIT_HTTP_LOW_SPEED_LIMIT is not set, not 1000"
planted "a job that lifts it" $w/make-lib.yml 's/\n    runs-on:/\n    env:\n      GIT_HTTP_LOW_SPEED_LIMIT: 0\n    runs-on:/' \
  "GIT_HTTP_LOW_SPEED_LIMIT: git's low speed is set here too"
planted "a run: that lifts it" $w/canary-artifacts.yml \
  's/\z/\n  new:\n    runs-on: ubuntu-latest\n    steps:\n      - run: git config --global http.lowspeedlimit 0\n/' \
  "jobs.new.steps.0.run: its text names git's low speed"
planted "an action's checkout without it" actions/validate-sha/action.yml 's/\n        GIT_HTTP_LOW_SPEED_LIMIT: 1000//' \
  "actions/validate-sha/action.yml: step 2's env: GIT_HTTP_LOW_SPEED_LIMIT is not set, not 1000"
planted "a script's fetch that lifts it" go-lib/tag-push-lib.sh 's/\z/\nGIT_HTTP_LOW_SPEED_LIMIT=0 gitauth fetch\n/' \
  "go-lib/tag-push-lib.sh: its text names git's low speed, and not to turn it off for a push"
planted "a push under the limit" go-lib/tag-push-push.sh 's/GIT_HTTP_LOW_SPEED_LIMIT=0 gitauth/gitauth/' \
  "go-lib/tag-push-push.sh: a push without GIT_HTTP_LOW_SPEED_LIMIT=0 before it"
# public-text/ has no push today: the rule finds each folder with a script, and is given no list of them.
planted "a git push in a script" public-text/run.sh 's/\z/\ngit push origin main\n/' \
  "public-text/run.sh: a push without GIT_HTTP_LOW_SPEED_LIMIT=0 before it"
# shellcheck disable=SC2016 # perl's text
planted "a git -C push in a script" public-text/run.sh 's/\z/\nif ! out=\$(git -C "\$work" push origin main); then exit 1; fi\n/' \
  "public-text/run.sh: a push without GIT_HTTP_LOW_SPEED_LIMIT=0 before it"
planted "a git -c push in a run:" $w/canary-artifacts.yml \
  's/\z/\n  new:\n    runs-on: ubuntu-latest\n    steps:\n      - run: git -c a=b push origin main\n/' \
  "jobs.new.steps.0.run: a push without GIT_HTTP_LOW_SPEED_LIMIT=0 before it"
planted "a git push in a comment, an echo and a refuse, and one with the limit off" public-text/run.sh \
  's/\z/\n# git push\necho "git push"\nrefuse "git push failed" # git push\nGIT_HTTP_LOW_SPEED_LIMIT=0 git push origin main\n/' ""

mkdir -p "$scratch/none/.github/workflows"
status=0
out=$(bash tests/fetch-limit/check.sh "$scratch/none" 2>&1) || status=$?
if [ "$status" -eq 1 ] && grep -qF 'the rule read nothing' <<<"$out"; then
  pass "red: a tree with no checkout"
else
  fail "a tree with no checkout" "exit $status, want 1: $out"
fi

# ---- The limit ---------------------------------------------------------------------------------

# ask <mode> <workflow> <seconds>: git asks a server of that mode for its refs, with the low speed lines of
# the workflow's top-level env, the time cut to 2 s, and is stopped after the seconds. Sets status (124:
# stopped, still waiting) and said, what git printed.
ask() {
  local port file limits=() line
  file=$scratch/port.$1.$((n += 1))
  while IFS= read -r line; do
    case $line in
    GIT_HTTP_LOW_SPEED_TIME=*) limits+=(GIT_HTTP_LOW_SPEED_TIME=2) ;;
    GIT_HTTP_LOW_SPEED_*=*) limits+=("$line") ;;
    esac
  done < <("$YQ" -o=json '.env // {}' "$2" | jq -r 'to_entries[] | "\(.key)=\(.value)"')
  perl tests/fetch-limit/server.pl "$1" "$file" >"$scratch/server.log" 2>&1 &
  server=$!
  for _ in $(seq 50); do
    [ ! -s "$file" ] || break
    sleep 0.1
  done
  [ -s "$file" ] || { status=1 said="the server did not start: $(cat "$scratch/server.log")"; stop; return; }
  port=$(cat "$file")
  status=0
  env -u GIT_HTTP_LOW_SPEED_LIMIT -u GIT_HTTP_LOW_SPEED_TIME -u http_proxy -u HTTP_PROXY -u all_proxy -u ALL_PROXY \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 ${limits[@]+"${limits[@]}"} \
    timeout "$3" git ls-remote "http://127.0.0.1:$port/x.git" >"$scratch/git.log" 2>&1 || status=$?
  said=$(tr '\n' ' ' <"$scratch/git.log")
  stop
}
slow='Operation too slow. Less than 1000 bytes/sec transferred the last 2 seconds'

ended() { # $1 the case, $2 the mode
  ask "$2" $w/go-lib.yml 15
  if [ "$status" -eq 128 ] && grep -qF "$slow" <<<"$said"; then
    pass "$1: $said"
  else
    fail "$1" "git's exit $status, want 128 and '$slow' (124: it still waited after 15 s): $said"
  fi
}
ended "a server that sends nothing is given up" silent
ended "a server that sends 5 bytes a second is given up" trickle

began=$SECONDS
ask living $w/go-lib.yml 15
took=$((SECONDS - began))
if [ "$status" -eq 128 ] && [ "$took" -ge 3 ] && ! grep -qF 'too slow' <<<"$said" && grep -qF 'fatal:' <<<"$said"; then
  pass "a slow server that goes on sending is heard to its end, $took s: $said"
else
  fail "a slow server that goes on sending" "git's exit $status after $took s, want 128 after 4 s for the answer itself, not for its speed: $said"
fi

# The same git, with the workflow's lines taken out.
for name in LIMIT TIME; do
  sed "/^  GIT_HTTP_LOW_SPEED_$name:/d" $w/go-lib.yml >"$scratch/no-$name.yml"
  ask silent "$scratch/no-$name.yml" 6
  if [ "$status" -eq 124 ]; then
    pass "red without GIT_HTTP_LOW_SPEED_$name: git still waits after 6 s"
  else
    fail "without GIT_HTTP_LOW_SPEED_$name" "git's exit $status, want 124, still waiting: $said"
  fi
done

if [ "$fails" -gt 0 ]; then
  echo "$fails failed"
  exit 1
fi
