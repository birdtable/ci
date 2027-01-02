#!/usr/bin/env bash
# The content suite: bash tests/run.sh content from the repository's root. It runs content.yml's
# scripts (content/prepare.sh, links.sh, secrets.sh) on small repositories it builds, with the real
# tools: lychee, hatch and gitleaks, named by LYCHEE, HATCH and GITLEAKS, or found in
# $CONTENT_TOOLS/bin, where standard-test's content job puts them with content/tools.sh. A tool
# that is not there is a failure, never a case left out. Needs bash, jq and git besides.
# shellcheck disable=SC2016 # bash -c scripts take their own $1 and $2
set -euo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/../git-env.sh"
cd "$(dirname "$0")/../.."
here=$PWD

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

tool() { # $1 env value, $2 name -> the path, or empty
  if [ -n "$1" ]; then echo "$1"
  elif [ -n "${CONTENT_TOOLS:-}" ] && [ -x "$CONTENT_TOOLS/bin/$2" ]; then echo "$CONTENT_TOOLS/bin/$2"
  fi
}
lychee=$(tool "${LYCHEE:-}" lychee)
hatch=$(tool "${HATCH:-}" hatch)
gitleaks=$(tool "${GITLEAKS:-}" gitleaks)
# The rules secrets.sh scans with, as tools.sh writes them beside the tools: GITLEAKS_RULES, or
# CONTENT_TOOLS/gitleaks-base.toml, with gitleaks's own config/gitleaks.toml beside it.
base_rules=${GITLEAKS_RULES:-}
if [ -z "$base_rules" ] && [ -n "${CONTENT_TOOLS:-}" ]; then base_rules=$CONTENT_TOOLS/gitleaks-base.toml; fi

scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
n=0

# new_repo: an empty repository in a folder of its own, its path in $r.
new_repo() {
  n=$((n + 1))
  r="$scratch/r$n"
  git init -q -b main "$r"
}
# commit <message>: every file of $r, committed; its sha in $c.
commit() {
  git -C "$r" add -A
  git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m "$1"
  c=$(git -C "$r" rev-parse HEAD)
}
# expect <case> <want exit: 0 or red> <line it must print, or empty> -- <command...>: runs the
# command in $r, with RUNNER_TEMP set as the runner sets it.
expect() {
  local name=$1 want=$2 says=$3 out status
  shift 4
  out=$(mktemp)
  set +e
  (cd "$r" && RUNNER_TEMP="$scratch" "$@") >"$out" 2>&1
  status=$?
  set -e
  if [ "$want" = 0 ] && [ "$status" != 0 ]; then
    fail "content/$name" "exit $status, want 0: $(tail -c 600 "$out" | tr '\n' ' ')"
  elif [ "$want" = red ] && [ "$status" = 0 ]; then
    fail "content/$name" "exit 0, want red: $(tail -c 600 "$out" | tr '\n' ' ')"
  elif [ -n "$says" ] && ! grep -qF -- "$says" "$out"; then
    fail "content/$name" "no line holding '$says' in: $(tail -c 600 "$out" | tr '\n' ' ')"
  else
    pass "content/$name"
  fi
  rm -f "$out"
}

# ---------------------------------------------------------------------------------------------------
# prepare.sh: the caller's script runs from a tracked path, and nothing else does.

prep="$here/content/prepare.sh"
new_repo
mkdir -p "$r/.github/ci" "$r/docs"
# shellcheck disable=SC2016 # $RUNNER_TEMP is the written script's, expanded when it runs
printf '#!/bin/sh\nset -eu\necho prepared >"$RUNNER_TEMP/prepared"\n' >"$r/.github/ci/prepare.sh"
printf 'exit 3\n' >"$r/.github/ci/fails.sh"
printf 'echo ran\n' >"$r/docs/x.sh"
ln -s .github/ci/prepare.sh "$r/link.sh"
commit one
printf 'echo untracked\n' >"$r/untracked.sh"

rm -f "$scratch/prepared"
expect prepare-runs 0 "prepare: .github/ci/prepare.sh" -- bash "$prep" .github/ci/prepare.sh
if [ "$(cat "$scratch/prepared" 2>/dev/null)" = prepared ]; then pass "content/prepare-runs: the script ran"; else fail "content/prepare-runs" "the script did not run"; fi
expect prepare-fails red "" -- bash "$prep" .github/ci/fails.sh
expect prepare-absolute red "is an absolute path" -- bash "$prep" "$r/.github/ci/prepare.sh"
expect prepare-climbs red "holds a . or .. part" -- bash "$prep" docs/../.github/ci/prepare.sh
expect prepare-dot red "holds a . or .. part" -- bash "$prep" ./.github/ci/prepare.sh
expect prepare-character red "holds a character outside" -- bash "$prep" '.github/ci/prepare.sh;echo'
expect prepare-untracked red "is not a file git tracks" -- bash "$prep" untracked.sh
expect prepare-folder red "is not a file git tracks" -- bash "$prep" .github/ci
expect prepare-link red "is not a file git tracks" -- bash "$prep" link.sh
expect prepare-missing red "is not a file git tracks" -- bash "$prep" nothing.sh

# ---------------------------------------------------------------------------------------------------
# links.sh: lychee, offline, over every tracked Markdown file.

links="$here/content/links.sh"
if [ -z "$lychee" ] || [ ! -x "$lychee" ]; then
  fail "content/links" "no lychee: set LYCHEE, or CONTENT_TOOLS with bin/lychee"
else
  new_repo
  mkdir -p "$r/docs"
  printf '# Top\n\n## A section\n\n[b](docs/b.md), [b part](docs/b.md#real-one), [self](#a-section), [root](/docs/b.md), [folder](docs/), [web](https://example.invalid/x)\n' >"$r/README.md"
  printf '# B\n\n## Real one\n' >"$r/docs/b.md"
  commit good
  expect links-good 0 "links: 2 Markdown files, offline" -- bash "$links" "$lychee"

  printf 'gone: [x](docs/missing.md)\n' >"$r/docs/c.md"
  commit missing
  expect links-missing-file red "File not found" -- bash "$links" "$lychee"

  printf 'gone: [x](b.md#nope)\n' >"$r/docs/c.md"
  commit anchor
  expect links-missing-anchor red "Cannot find fragment" -- bash "$links" "$lychee"

  # A file lychee would read as an option, were it given neither after -- nor as ./<path> (each
  # alone is enough): lychee refuses the argument, and a name it knew would run that option instead.
  git -C "$r" rm -q docs/c.md
  printf 'gone: [x](docs/missing.md)\n' >"$r/--version.md"
  commit option
  expect links-option-name red "File not found" -- bash "$links" "$lychee"

  # A Markdown file git does not track is not read.
  git -C "$r" rm -q -- --version.md
  commit tidy
  printf 'gone: [x](docs/missing.md)\n' >"$r/untracked.md"
  expect links-untracked 0 "links: 2 Markdown files, offline" -- bash "$links" "$lychee"

  new_repo
  printf 'text\n' >"$r/a.txt"
  commit none
  expect links-no-markdown red "tracks no Markdown file" -- bash "$links" "$lychee"
fi

# ---------------------------------------------------------------------------------------------------
# secrets.sh: hatch secrets over the run's commits, with the base's rules.

sec="$here/content/secrets.sh"
# A GitHub token's shape, built here so no file holds one, nor a string a scan of this file would
# take for one: ghp_ and 36 hex characters of a hash.
token="gh""p_$(printf 'content canary' | git hash-object --stdin | cut -c1-36)"
[ "${#token}" = 40 ] || fail "content/secrets" "the planted token is ${#token} characters, not 40"

if [ -z "$hatch" ] || [ ! -x "$hatch" ] || [ -z "$gitleaks" ] || [ ! -x "$gitleaks" ] || [ -z "$base_rules" ] || [ ! -f "$base_rules" ]; then
  fail "content/secrets" "no hatch, gitleaks or gitleaks-base.toml: set HATCH, GITLEAKS and GITLEAKS_RULES, or CONTENT_TOOLS as content/tools.sh fills it"
else
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  printf 'clean\n' >>"$r/a.txt"
  commit clean
  expect secrets-clean 0 "with gitleaks's own rules" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  printf 'token = "%s"\n' "$token" >"$r/b.txt"
  commit planted
  planted=$c
  expect secrets-planted red ":b.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  # Removing it in a later commit does not clear the range: the commit that added it is scanned.
  git -C "$r" rm -q b.txt
  commit removed
  expect secrets-planted-then-removed red ":b.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-push red ":b.txt:github-pat:" -- env EVENT=push BEFORE="$base" SHA="$planted" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  # A push of several commits is scanned whole, not only the commit pushed last.
  expect secrets-push-then-removed red ":b.txt:github-pat:" -- env EVENT=push BEFORE="$base" SHA="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-push-no-before red ":b.txt:github-pat:" -- env EVENT=push BEFORE=0000000000000000000000000000000000000000 SHA="$planted" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-push-clean 0 "" -- env EVENT=push BEFORE="$planted" SHA="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-event red "this run is 'pull_request_target'" -- env EVENT=pull_request_target BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-short-sha red "is not a full commit sha" -- env EVENT=pull_request BASE="${base:0:12}" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-not-in-clone red "is not a commit in the clone" -- env EVENT=pull_request BASE=0123456789abcdef0123456789abcdef01234567 HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # The base's .gitleaks.toml is the rules: a rule only it holds finds what the head adds.
  new_repo
  word="CONTENT""CANARY"
  printf '[extend]\nuseDefault = true\n\n[[rules]]\nid = "content-canary"\nregex = %s%s[0-9]{8}%s\n' "'''" "$word" "'''" >"$r/.gitleaks.toml"
  commit rules
  base=$c
  printf '%s12345678\n' "$word" >"$r/a.txt"
  commit word
  expect secrets-base-rules red ":a.txt:content-canary:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # A pull request that changes the rules is red, whatever the change, where no reviewer reads it: the next
  # range would be scanned by rules that no one read. Where one does, see rules-root below.
  git -C "$r" reset -q --hard "$base"
  printf '# looser\n' >>"$r/.gitleaks.toml"
  commit looser
  expect secrets-rules-changed red "change the rules file .gitleaks.toml, which is read at the base alone, and no reviewer reads this range" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # With no rules at the base, a .gitleaks.toml the head adds is refused where no reviewer reads it: its allow-list
  # would drop the planted token. secrets.sh refuses it by name, as hatch lets a root one by.
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  printf '[allowlist]\npaths = ["b.txt"]\n' >"$r/.gitleaks.toml"
  printf 'token = "%s"\n' "$token" >"$r/b.txt"
  commit allow
  expect secrets-rules-added red "change the rules file .gitleaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # A change to CHANGELOG.md alone, which changes reads as non-code, is scanned like any other.
  new_repo
  printf '# Changelog\n' >"$r/CHANGELOG.md"
  commit base
  base=$c
  printf -- '- deploy with token %s\n' "$token" >>"$r/CHANGELOG.md"
  commit changelog
  expect secrets-changelog-only red ":CHANGELOG.md:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # A file whose first bytes are a file type's magic, then the token: the range scan finds it. Each
  # fixture is first shown to be a file gitleaks's file reader takes for binary (gitleaks stdin gives
  # no finding, where it finds the same token after a plain first line), so a fixture that stops being
  # one fails here rather than passing a case that tests nothing. The name is .txt: gitleaks's own
  # rules allow some binary extensions by path, which is not what these cases test.
  # magic_file <kind> <file> [<filler bytes before the token>]: the file, its magic first.
  magic_file() {
    case $1 in
    plain) printf 'x' ;;
    pdf) printf '%%PDF-1.7' ;;
    rtf) printf '{\\rtf1' ;;
    wasm) printf '\0asm\1\0\0\0' ;;
    tar) printf '%0257d' 0 | tr 0 x && printf 'ustar' ;; # a tar's magic is at byte 257
    esac >"$2"
    printf '\n' >>"$2"
    if [ -n "${3:-}" ]; then head -c "$3" /dev/zero | tr '\0' 'a' | fold -w 79 >>"$2" && printf '\n' >>"$2"; fi
    printf 'token = "%s"\n' "$token" >>"$2"
  }
  # stdin_findings <file>: how many findings gitleaks stdin gives the file.
  stdin_findings() {
    "$gitleaks" stdin --no-banner --no-color --redact --exit-code 0 --log-level error \
      --report-format json --report-path "$scratch/stdin.json" <"$1" >/dev/null 2>&1 || { echo error; return; }
    jq length "$scratch/stdin.json"
  }
  magic_file plain "$scratch/magic"
  if [ "$(stdin_findings "$scratch/magic")" = 1 ]; then pass "content/secrets-magic-fixture (plain)"; else fail "content/secrets-magic-fixture (plain)" "gitleaks stdin did not find the token after a plain first line"; fi
  for kind in pdf rtf wasm tar; do
    magic_file "$kind" "$scratch/magic"
    got=$(stdin_findings "$scratch/magic")
    if [ "$got" = 0 ]; then pass "content/secrets-magic-fixture ($kind)"; else fail "content/secrets-magic-fixture ($kind)" "gitleaks stdin gave '$got' findings, not 0: the fixture is not a file it passes over"; fi

    # Added alone; added beside a clean change in another file, so the commit is scanned and counted
    # whatever gitleaks does with the one file; added, then replaced by a later commit of the range.
    new_repo
    printf 'base\n' >"$r/a.txt"
    commit base
    base=$c
    magic_file "$kind" "$r/f.txt"
    commit alone
    expect "secrets-magic-alone ($kind)" red ":f.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    git -C "$r" reset -q --hard "$base"
    magic_file "$kind" "$r/f.txt"
    printf 'more\n' >>"$r/a.txt"
    commit beside
    expect "secrets-magic-beside ($kind)" red ":f.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    expect "secrets-magic-push ($kind)" red ":f.txt:github-pat:" -- env EVENT=push BEFORE="$base" SHA="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    printf 'clean\n' >"$r/f.txt"
    commit replaced
    expect "secrets-magic-replaced ($kind)" red ":f.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    expect "secrets-magic-after ($kind)" 0 "" -- env EVENT=pull_request BASE="$(git -C "$r" rev-parse "$c~1")" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  done

  # The text of each commit of the range is read, a merge's too, and a finding there is named by its rule and
  # its commit, never by its value. The same history with clean messages is green.
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  merged() { # merged <the commit's message> <the merge's message>: a branch merged into another, from base
    git -C "$r" switch -q --detach "$base"
    printf 'side\n' >"$r/side.txt"
    commit "$1"
    side=$c
    git -C "$r" switch -q --detach "$base"
    printf 'own\n' >>"$r/a.txt"
    commit own
    git -C "$r" -c user.name=t -c user.email=t@example.invalid merge -q --no-ff -m "$2" "$side"
    c=$(git -C "$r" rev-parse HEAD)
  }
  merged side merge
  expect secrets-message-clean 0 "3 commits scanned, no secret found" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  merged "side

token = $token" merge
  expect secrets-message red "rule github-pat in commit $side" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-message-push red "rule github-pat in commit $side" -- env EVENT=push BEFORE="$base" SHA="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  merged side "merge

token = $token"
  expect secrets-message-merge red "rule github-pat in commit $c" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  (cd "$r" && env RUNNER_TEMP="$scratch" EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules") >"$scratch/message.txt" 2>&1 || true
  if [ ! -s "$scratch/message.txt" ] || grep -qF "$token" "$scratch/message.txt"; then
    fail content/secrets-message-not-shown "the log is empty or holds the token"
  else
    pass content/secrets-message-not-shown
  fi

  # A file past hatch's own size cap (10 MB, so 11 MB and up) is read like any other.
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  awk 'BEGIN { for (i = 0; i < 500000; i++) print "a line of a large file" }' >"$r/f.txt"
  printf '\ntoken = "%s"\n' "$token" >>"$r/f.txt"
  commit past-the-cap
  expect secrets-large red ":f.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # Past gitleaks's first read of a file (100 kB) and a pipe's buffer: the token at the end of a large
  # magic-headed file is found, and the same file rebuilt clean in a later commit passes.
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  magic_file wasm "$r/f.txt" 300000
  commit large
  expect secrets-magic-large red ":f.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  large=$c
  sed '$d' "$r/f.txt" >"$scratch/rebuilt"
  printf 'rebuilt\n' >>"$scratch/rebuilt"
  cp "$scratch/rebuilt" "$r/f.txt"
  commit rebuilt
  expect secrets-magic-large-rebuilt 0 "" -- env EVENT=pull_request BASE="$large" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # gitleaks's own rules allow by path: images, documents and binaries by extension, go.sum, lockfiles,
  # vendor/ and node_modules/. secrets.sh scans with gitleaks-base.toml, the same rules less every
  # allowance by path, so a token at each such path is red, with no .gitleaks.toml and with one that
  # takes the defaults. Each path is first shown to be one gitleaks's own rules pass over (gitleaks dir
  # gives no finding there, where it finds the same token in f.txt), so a path that stops being one
  # fails here rather than passing a case that tests nothing.
  allowed="f.bin f.png f.pdf go.sum package-lock.json node_modules/x/index.js vendor/github.com/x/y/z.go"
  # dir_findings <path>: how many findings gitleaks dir, with its own rules, gives the token at <path>.
  dir_findings() {
    rm -rf "$scratch/dir" && mkdir -p "$scratch/dir/$(dirname "$1")"
    printf 'token = "%s"\n' "$token" >"$scratch/dir/$1"
    "$gitleaks" dir --no-banner --no-color --redact --exit-code 0 --log-level error \
      --report-format json --report-path "$scratch/dir.json" "$scratch/dir" >/dev/null 2>&1 || { echo error; return; }
    jq length "$scratch/dir.json"
  }
  if [ "$(dir_findings f.txt)" = 1 ]; then pass "content/secrets-path-fixture (f.txt)"; else fail "content/secrets-path-fixture (f.txt)" "gitleaks dir did not find the token in f.txt"; fi
  for p in $allowed; do
    got=$(dir_findings "$p")
    if [ "$got" = 0 ]; then pass "content/secrets-path-fixture ($p)"; else fail "content/secrets-path-fixture ($p)" "gitleaks dir gave '$got' findings, not 0: gitleaks's own rules do not allow $p"; fi
  done
  for rules in none useDefault; do
    new_repo
    printf 'base\n' >"$r/a.txt"
    if [ "$rules" = useDefault ]; then printf '[extend]\nuseDefault = true\n' >"$r/.gitleaks.toml"; fi
    commit base
    base=$c
    for p in $allowed; do
      git -C "$r" reset -q --hard "$base"
      mkdir -p "$r/$(dirname "$p")"
      printf 'token = "%s"\n' "$token" >"$r/$p"
      commit "$p"
      expect "secrets-path ($rules, $p)" red ":$p:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    done
  done

  # A repository's own allowance by path still applies, and brings none of gitleaks's back.
  new_repo
  printf 'base\n' >"$r/a.txt"
  printf "[extend]\nuseDefault = true\n\n[allowlist]\ndescription = \"fixtures\"\npaths = ['''(^|/)fixtures/''']\n" >"$r/.gitleaks.toml"
  commit base
  base=$c
  mkdir -p "$r/fixtures"
  printf 'token = "%s"\n' "$token" >"$r/fixtures/t.txt"
  commit own
  expect secrets-path-own-allowance 0 "useDefault takes gitleaks's own rules less" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  printf 'token = "%s"\n' "$token" >"$r/f.bin"
  commit own-and-bin
  expect secrets-path-own-allowance-bin red ":f.bin:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # Real lockfiles, which gitleaks's own rules pass over by path, pass on their lines alone: a go.sum
  # added and then updated (a module's go.sum at two of its releases), and an npm lockfile added whole.
  lockfiles="$here/tests/content/lockfiles"
  for rules in none useDefault; do
    new_repo
    printf 'base\n' >"$r/a.txt"
    if [ "$rules" = useDefault ]; then printf '[extend]\nuseDefault = true\n' >"$r/.gitleaks.toml"; fi
    commit base
    base=$c
    cp "$lockfiles/go.sum.before" "$r/go.sum"
    commit go.sum
    cp "$lockfiles/go.sum.after" "$r/go.sum"
    commit go.sum-update
    expect "secrets-lockfile-go-sum-update ($rules)" 0 "" -- env EVENT=pull_request BASE="$(git -C "$r" rev-parse "$c~1")" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
    cp "$lockfiles/package-lock.json.fixture" "$r/package-lock.json"
    commit package-lock
    expect "secrets-lockfile-all ($rules)" 0 "" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  done

  # A whole Go checksum line in a Go checksum file is no generic-api-key (content/gosum-allowance.toml), and
  # nothing else is let by. gosum_set holds the whole set of findings, each <path>:<rule>:<line>, to the ones
  # wanted, so a finding lost and one too many are both red. Real checksum lines whose module path holds auth
  # or api, which the rule reads as a key, are built from their fields, so this file holds none whole; each
  # key is made here. The lines other/go.sum wants are two other rules', aws-access-token's in a module path.
  gosum_set() { # gosum_set <case> <base> <head> <findings wanted, sorted, one a line, or empty>
    local out status=0 got
    out=$(cd "$r" && RUNNER_TEMP="$scratch" EVENT=pull_request BASE="$2" HEAD="$3" bash "$sec" "$hatch" "$gitleaks" "$base_rules" 2>&1) || status=$?
    got=$(grep -oE ':[^ :]+:[a-z-]+:[0-9]+' <<<"$out" | cut -c2- | LC_ALL=C sort -u) || true
    if [ "$got" != "$4" ]; then fail "content/$1" "found '$(tr '\n' ' ' <<<"$got")', want '$(tr '\n' ' ' <<<"$4")': $(tail -c 600 <<<"$out" | tr '\n' ' ')"
    elif { [ -z "$4" ] && [ "$status" != 0 ]; } || { [ -n "$4" ] && [ "$status" = 0 ]; }; then fail "content/$1" "exit $status: $(tail -c 600 <<<"$out" | tr '\n' ' ')"
    else pass "content/$1"; fi
  }
  sum() { printf '%s %s h1:%s' "$1" "$2" "$3"; }
  auth1=$(sum golang.org/x/oauth2 v0.37.0 "JUlcxA8oAtauLfiH8FX2/FkAWHAdi0QtGCGc+hofE98=")
  auth2=$(sum cloud.google.com/go/auth v0.24.0 "UYMbF8otPZnLAkNJ5/LYQYOq0ARcJS1P4JqTeMKbCYU=")
  api=$(sum google.golang.org/api v0.126.0 "q4GJq+cAdMAC7XP7njvQ4tvohGLiSlytuL4BQxbIZ+o=")
  gomod=$(sum golang.org/x/oauth2 v0.37.0/go.mod "IxwZNxUULJmpBFf9K/9NTMSIfZZuvuTy1gGxhigP/58=")
  key=$(for i in 1 2 3; do printf 'content gosum fixture %s' "$i" | git hash-object --stdin; done | tr -d '\n' | cut -c1-40 | tr 0-9a-f 'gH7jK2mNpQ4rStV9')
  id="AK""IA$(printf 'content gosum id' | git hash-object --stdin | cut -c1-16 | tr 0-9a-f 'A2B3C4D5E6F7GHIJ')"
  name="api""_key"
  keyline="$name = \"$key\""
  hash=${auth1##*h1:}
  # A key and its name in base64, as long as a checksum: gitleaks decodes it, and the decoded line is no
  # checksum line. These 22 characters of the key are over the rule's entropy floor of 3.5; its first 22 are not.
  coded=$(printf '%s="%s"' "$name" "${key:18:22}" | base64)
  if [ "${#key}" = 40 ] && [ "${#id}" = 20 ] && [ "${#coded}" = 44 ]; then pass content/secrets-gosum-made; else fail content/secrets-gosum-made "the made-up values are ${#key}, ${#id} and ${#coded} characters, not 40, 20 and 44"; fi
  for rules in none useDefault own; do
    new_repo
    printf 'base\n' >"$r/a.txt"
    case $rules in
    useDefault) printf '[extend]\nuseDefault = true\n' >"$r/.gitleaks.toml" ;;
    # A repository's own global allowance, and its own allowance on the same rule.
    own) printf "[extend]\nuseDefault = true\n\n[allowlist]\nregexes = ['''own-fixture''']\n\n[[rules]]\nid = \"generic-api-key\"\n[[rules.allowlists]]\nregexes = ['''own-other-fixture''']\n" >"$r/.gitleaks.toml" ;;
    esac
    commit base
    base=$c
    # Green: a checksum line first, in the middle and last, and alone with no newline at its end.
    mkdir -p "$r/mod" "$r/tools" "$r/one"
    for p in go.sum go.work.sum mod/go.sum tools/hatch.sum; do printf '%s\n' "$auth1" "$gomod" "$api" "$auth2" >"$r/$p"; done
    printf '%s' "$auth1" >"$r/one/go.sum"
    commit sums
    gosum_set "secrets-gosum-green ($rules)" "$base" "$c" ""
    # Red, in a checksum file: a key on a line of its own, before and after a checksum on its line, after a
    # lone carriage return, in the module field and the version field, and in the checksum's place, encoded; a
    # last line with no newline; and another rule's secrets.
    git -C "$r" reset -q --hard "$base"
    mkdir -p "$r/own" "$r/before" "$r/after" "$r/cr" "$r/module" "$r/version" "$r/coded" "$r/last" "$r/other"
    printf '%s\n' "$keyline" "$auth1" "$keyline" "$auth2" "$keyline" >"$r/own/go.sum"
    printf '%s %s\n' "$keyline" "$auth1" >"$r/before/go.sum"
    printf '%s %s\n' "$auth1" "$keyline" >"$r/after/go.sum"
    printf '%s\r%s\n' "$auth1" "$keyline" >"$r/cr/go.sum"
    printf '%s\n' "$(sum "$name=$key" v0 "$hash")" >"$r/module/go.sum"
    printf '%s\n' "$(sum example.com/m "v0.1.0:$name=$key" "$hash")" >"$r/version/go.sum"
    printf '%s\n' "$(sum example.com/m v0.1.0 "$coded")" >"$r/coded/go.sum"
    printf '%s\n%s' "$auth1" "$keyline" >"$r/last/go.sum"
    printf '%s\n' "$(sum "example.com/$id" v1.0.0 "$hash")" "token = \"$token\"" >"$r/other/go.sum"
    commit keys
    gosum_set "secrets-gosum-keys ($rules)" "$base" "$c" "after/go.sum:generic-api-key:1
before/go.sum:generic-api-key:1
coded/go.sum:generic-api-key:1
cr/go.sum:generic-api-key:1
last/go.sum:generic-api-key:2
module/go.sum:generic-api-key:1
other/go.sum:aws-access-token:1
other/go.sum:github-pat:2
own/go.sum:generic-api-key:1
own/go.sum:generic-api-key:3
own/go.sum:generic-api-key:5
version/go.sum:generic-api-key:1"
    # Red, for the path: the same checksum lines in a file that is no Go checksum file.
    git -C "$r" reset -q --hard "$base"
    mkdir -p "$r/docs" "$r/tools/a" "$r/x/tools"
    for p in docs/x.sum go.sum.txt sums.go tools/a/x.sum x/tools/hatch.sum xgo.sum; do printf '%s\n' "$auth1" "$api" "$auth2" >"$r/$p"; done
    commit paths
    gosum_set "secrets-gosum-paths ($rules)" "$base" "$c" "$(for p in docs/x.sum go.sum.txt sums.go tools/a/x.sum x/tools/hatch.sum xgo.sum; do printf "$p:generic-api-key:%s\n" 1 2 3; done)"
  done
  # Red: the same line in a commit's message, which is no file.
  new_repo
  printf 'a\n' >"$r/a.txt"
  commit base
  base=$c
  printf 'b\n' >"$r/a.txt"
  commit "$auth1"
  expect secrets-gosum-message red "rule generic-api-key in commit $c" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # What could take gitleaks's own rules other than by `[extend] useDefault = true` is refused: an
  # [extend] path, a dotted or inline extend key, a key spelled with an escape, and a key hidden
  # behind a lone carriage return in a comment line.
  refused_rules() { # refused_rules <name> <says> <.gitleaks.toml body, printf format>
    new_repo
    printf 'base\n' >"$r/a.txt"
    # shellcheck disable=SC2059 # the body is the format
    printf "$3" >"$r/.gitleaks.toml"
    commit base
    base=$c
    printf 'more\n' >>"$r/a.txt"
    commit more
    expect "secrets-rules-refused ($1)" red "$2" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  }
  refused_rules path "is not useDefault = true or false" '[extend]\npath = "other.toml"\n'
  refused_rules dotted "the word extend" 'extend.useDefault = true\n'
  refused_rules inline "the word extend" 'extend = { useDefault = true }\n'
  refused_rules header "the word extend" '[ extend ]\nuseDefault = true\n'
  refused_rules escape '\u, \U or \x' '[extend]\n"use\\u0044efault" = true\n'
  refused_rules carriage-return "the word extend" '# rules\rextend.useDefault = true\n'

  # secrets-config names the rules file in place of the root .gitleaks.toml, read at the base alone.
  # The named file's own rule finds what the head adds, its allowance by path applies, and a token the
  # same head adds beside the allowed text is still red. With no secrets-config the root rules apply.
  cfg_repo() { # cfg_repo: a repository whose base holds gate/leaks.toml, the canary rule with an allowance for ok/
    new_repo
    mkdir -p "$r/gate"
    printf "[extend]\nuseDefault = true\n\n[[rules]]\nid = \"content-canary\"\nregex = '''%s[0-9]{8}'''\n\n[[allowlists]]\ndescription = \"ok\"\ncondition = \"AND\"\ntargetRules = [\"content-canary\"]\npaths = ['''^ok/''']\n" "$word" >"$r/gate/leaks.toml"
    printf 'base\n' >"$r/a.txt"
    commit base
    base=$c
  }
  cfg_repo
  mkdir -p "$r/ok"
  printf '%s12345678\n' "$word" >"$r/ok/a.txt"
  commit allowed
  allowed=$c
  expect secrets-config-green 0 "with the rules of gate/leaks.toml at $base" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-config-push-green 0 "with the rules of gate/leaks.toml at $c" -- env EVENT=push BEFORE="$base" SHA="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  printf 'token = "%s"\n' "$token" >"$r/ok/b.txt"
  commit token
  expect secrets-config-token red ":ok/b.txt:github-pat:" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" reset -q --hard "$allowed"
  printf '%s12345678\n' "$word" >"$r/a.txt"
  commit outside
  expect secrets-config-rule red ":a.txt:content-canary:" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-config-unset 0 "there is no .gitleaks.toml at $base" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # Where no reviewer reads it, a range that changes the named file is red whatever the change, as one that
  # changes .gitleaks.toml is, so the allowance it would add never applies: a change, a change put back by a later commit, a
  # deletion, and a folder above it turned into a link.
  cfg_repo
  printf 'token = "%s"\n' "$token" >"$r/b.txt"
  printf "\n[[allowlists]]\npaths = ['''^b\\\\.txt$''']\n" >>"$r/gate/leaks.toml"
  commit looser
  expect secrets-config-changed red "change the rules file gate/leaks.toml, which is read at the base alone, and no reviewer reads this range" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-config-changed-push red "change the rules file gate/leaks.toml" -- env EVENT=push BEFORE="$base" SHA="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" show "$base:gate/leaks.toml" >"$r/gate/leaks.toml"
  commit restored
  expect secrets-config-changed-back red "change the rules file gate/leaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" reset -q --hard "$base"
  git -C "$r" rm -q gate/leaks.toml
  commit deleted
  expect secrets-config-deleted red "change the rules file gate/leaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" reset -q --hard "$base"
  mkdir -p "$r/elsewhere"
  git -C "$r" mv gate/leaks.toml elsewhere/leaks.toml
  rmdir "$r/gate"
  ln -s elsewhere "$r/gate"
  commit linked
  expect secrets-config-folder-linked red "change the rules file gate/leaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # A pull request that adds the named file is red: the base has none, and the range changes it.
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  mkdir -p "$r/gate"
  printf "[extend]\nuseDefault = true\n\n[[allowlists]]\npaths = ['''^b\\\\.txt$''']\n" >"$r/gate/leaks.toml"
  printf 'token = "%s"\n' "$token" >"$r/b.txt"
  commit added
  expect secrets-config-added red "change the rules file gate/leaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  # With a named rules file, a root .gitleaks.toml the range adds or changes is still refused, even taken out again;
  # a range that only deletes one is not.
  cfg_repo
  printf '[allowlist]\npaths = ["b.txt"]\n' >"$r/.gitleaks.toml"
  printf 'token = "%s"\n' "$token" >"$r/b.txt"
  commit root-rules
  expect secrets-config-root-added red "adds or changes a root .gitleaks.toml, and the rules here are gate/leaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" rm -q .gitleaks.toml b.txt
  commit root-rules-out
  expect secrets-config-root-added-out red "adds or changes a root .gitleaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect secrets-config-root-deleted 0 "hatch secrets: green" -- env EVENT=pull_request BASE="$(git -C "$r" rev-parse HEAD~1)" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" reset -q --hard "$base"
  c=$base
  # A named file the base lacks is red, never gitleaks's rules alone.
  expect secrets-config-missing red "the rules file gate/other.toml is not at $base" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/other.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # The one change of the rules file that can be green: a range that changes that file and nothing else, where
  # a reviewer reads it (RULES_ALONE=reviewed). It is scanned by the rules it replaces, and says in a warning
  # and in the job's summary, with the diff, that the rules change. sum is that summary, emptied for each case.
  sum=$scratch/summary.md
  alone="the secrets rules change here, in gate/leaks.toml, and this check does not hold them: they need a reviewer's verdict that names the file"
  # rules_pr <case> <want> <says> [NAME=value...]: the pull request $base..$c. rules_push: the push $before..$c.
  rules_pr() {
    local name=$1 want=$2 says=$3
    shift 3
    : >"$sum"
    expect "$name" "$want" "$says" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml RULES_ALONE=reviewed GITHUB_STEP_SUMMARY="$sum" "$@" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  }
  rules_push() { # <case> <want> <says> <before>
    : >"$sum"
    expect "$1" "$2" "$3" -- env EVENT=push BEFORE="$4" SHA="$c" SECRETS_CONFIG=gate/leaks.toml RULES_ALONE=reviewed GITHUB_STEP_SUMMARY="$sum" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  }
  sum_has() { if grep -qF -- "$2" "$sum"; then pass "content/$1"; else fail "content/$1" "the summary has no '$2': $(head -c 400 "$sum")"; fi; }
  sum_empty() { if [ ! -s "$sum" ]; then pass "content/$1"; else fail "content/$1" "the summary is not empty: $(head -c 400 "$sum")"; fi; }
  merge() { # merge <message> <branch> [option...]: into the branch checked out; its sha in $c
    local m=$1 b=$2
    shift 2
    git -C "$r" -c user.name=t -c user.email=t@example.invalid merge -q --no-ff "$@" -m "$m" "$b"
    c=$(git -C "$r" rev-parse HEAD)
  }
  loosen() { printf "\n[[allowlists]]\ndescription = \"looser\"\nregexes = ['''%s''']\n" "$word" >>"$r/gate/leaks.toml"; }

  cfg_repo
  git -C "$r" switch -q -c topic
  loosen
  commit looser
  topic=$c
  rules_pr rules-alone 0 "::warning title=secrets rules::$alone"
  sum_has rules-alone-summary "$alone"
  sum_has rules-alone-diff '    +description = "looser"'
  rules_pr rules-alone-by-the-old 0 "with the rules of gate/leaks.toml at $base"
  # Where no reviewer reads the range, as in tag-push, the same change is red.
  rules_pr rules-alone-unread red "and no reviewer reads this range" RULES_ALONE=
  sum_empty rules-alone-unread-summary
  # The push that lands it brings the same commits: scanned by the rules at BEFORE, and red with no BEFORE.
  rules_push rules-alone-push 0 "with the rules of gate/leaks.toml at $base" "$base"
  sum_has rules-alone-push-summary "$alone"
  rules_push rules-alone-push-no-before red "the push names no earlier commit" 0000000000000000000000000000000000000000
  # Landed by a merge commit on a main that moved on meanwhile, which holds files the branch never had.
  git -C "$r" switch -q main
  printf 'more\n' >"$r/later.txt"
  commit later
  moved=$c
  merge land topic
  rules_push rules-alone-push-merge 0 "with the rules of gate/leaks.toml at $moved" "$moved"
  landed=$c
  # A push that does not follow BEFORE, a forced one, has no rules of its own to be scanned by.
  git -C "$r" switch -q --detach "$topic"
  c=$topic
  rules_push rules-alone-push-forced red "the push does not follow $moved" "$moved"
  # Another branch that merges in the main that changed the rules changes none itself; one whose merge keeps
  # the old rules does.
  git -C "$r" switch -q -c other "$base"
  printf 'other\n' >"$r/other.txt"
  commit other
  other=$c
  base=$landed
  merge update main
  rules_pr rules-merged-in 0 "with the rules of gate/leaks.toml at $landed"
  sum_empty rules-merged-in-summary
  git -C "$r" reset -q --hard "$other"
  merge update-ours main -s ours
  rules_pr rules-merged-back red "change the rules file gate/leaks.toml"

  # A secret in the rules file itself is found by the rules it replaces, though its own would let it by, and
  # the diff that holds it is not shown.
  cfg_repo
  loosen
  printf '# %s12345678\n' "$word" >>"$r/gate/leaks.toml"
  commit looser-with-word
  rules_pr rules-alone-secret red ":gate/leaks.toml:content-canary:"
  sum_empty rules-alone-secret-summary

  # Any other path in the range is red: in the same commit, in one of its own, and taken out again.
  cfg_repo
  loosen
  printf 'x\n' >"$r/x.txt"
  commit both
  rules_pr rules-and-file red "and another file beside it"
  git -C "$r" reset -q --hard "$base"
  loosen
  commit looser
  printf 'x\n' >"$r/x.txt"
  commit file
  rules_pr rules-and-file-later red "changed beside the rules file: x.txt"
  rules_push rules-and-file-push red "and another file beside it" "$base"
  git -C "$r" rm -q x.txt
  commit file-out
  rules_pr rules-and-file-out red "and another file beside it"
  # On a side branch whose merge drops it, so that no file of the branch's own line shows it.
  git -C "$r" switch -q -c side "$base"
  printf 'x\n' >"$r/x.txt"
  commit side-file
  git -C "$r" switch -q --detach "$base"
  loosen
  commit looser
  merge drop-side side -s ours
  rules_pr rules-and-file-dropped red "changed beside the rules file: x.txt"

  # Two ends with two merge bases, which differ in the rules alone: each branch merged the other's first
  # commit. The diff against one of them would not show the whole change.
  cfg_repo
  git -C "$r" switch -q -c topic
  git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m empty
  topic=$(git -C "$r" rev-parse HEAD)
  git -C "$r" switch -q main
  loosen
  commit looser
  first=$c
  merge main-takes-topic "$topic"
  base=$c
  git -C "$r" switch -q topic
  merge topic-takes-main "$first"
  printf '# more\n' >>"$r/gate/leaks.toml"
  commit more
  rules_pr rules-two-bases red "its two ends have more than one merge base"

  # A base that moved on since the branch left it. Where it changed another file, the branch's rules are
  # those that land. Where it changed the rules too, they are not, until the branch merges the base in.
  cfg_repo
  git -C "$r" switch -q -c topic
  loosen
  commit looser
  topic=$c
  git -C "$r" switch -q main
  printf 'more\n' >"$r/later.txt"
  commit later
  base=$c
  c=$topic
  rules_pr rules-base-moved 0 "::warning title=secrets rules::$alone"
  { printf '# the base\n' && cat "$r/gate/leaks.toml"; } >"$scratch/moved.toml"
  cp "$scratch/moved.toml" "$r/gate/leaks.toml"
  commit base-rules
  base=$c
  c=$topic
  rules_pr rules-base-rules-moved red "and the base changed it too since this branch left it"
  sum_empty rules-base-rules-moved-summary
  git -C "$r" switch -q topic
  merge topic-takes-base main
  rules_pr rules-base-rules-merged-in 0 "with the rules of gate/leaks.toml at $base"
  sum_has rules-base-rules-merged-in-diff '    +description = "looser"'

  # The file is changed in place: never renamed, deleted, put back after that, or made a link. A named one is never
  # added either: a named file must be at the base. The first root .gitleaks.toml is below, at rules-first.
  git -C "$r" reset -q --hard "$base"
  git -C "$r" mv gate/leaks.toml gate/rules.toml
  commit renamed
  rules_pr rules-renamed red "and another file beside it"
  git -C "$r" reset -q --hard "$base"
  git -C "$r" rm -q gate/leaks.toml
  commit deleted
  rules_pr rules-deleted red "$c does not hold it as a regular file"
  deleted=$c
  mkdir -p "$r/gate"
  git -C "$r" show "$base:gate/leaks.toml" >"$r/gate/leaks.toml"
  loosen
  commit put-back
  rules_pr rules-deleted-put-back red "$deleted does not hold it as a regular file"
  git -C "$r" reset -q --hard "$base"
  ln -sf ../a.txt "$r/gate/leaks.toml"
  commit linked
  rules_pr rules-linked red "$c does not hold it as a regular file"
  new_repo
  printf 'base\n' >"$r/a.txt"
  commit base
  base=$c
  mkdir -p "$r/gate"
  loosen
  commit added
  rules_pr rules-added-alone red "the rules file gate/leaks.toml is not at $base"

  # New rules that this script or gitleaks could not read as the next base's are red now, not in every later range.
  for new in 'extend|extend.path = "x.toml"|it holds the word extend' 'escape|title = "\\u0041"|it holds \u, \U or \x' \
    'toml|x = [|gitleaks cannot load the rules file gate/leaks.toml' "regex|[[rules]]\\nid = \"y\"\\nregex = \"(\"|gitleaks cannot load the rules file gate/leaks.toml"; do
    IFS='|' read -r name text says <<<"$new"
    cfg_repo
    printf '\n%b\n' "$text" >>"$r/gate/leaks.toml"
    commit unreadable
    rules_pr "rules-unreadable ($name)" red "$says"
    sum_empty "rules-unreadable-summary ($name)"
  done

  # The diff is inert text, whole: each line is indented, a control character or a letter past ASCII is spelled
  # out, a .gitattributes that calls the file binary hides nothing, and a long one is cut by name.
  cfg_repo
  printf '*.toml binary\n' >"$r/.gitattributes"
  commit attributes
  base=$c
  printf '# ```\n# </code></pre><b>x\n# a\r# b\n# \342\200\256c\n' >>"$r/gate/leaks.toml"
  commit markup
  rules_pr rules-diff-inert 0 "$alone"
  sum_has rules-diff-inert-fence '    +# ```'
  sum_has rules-diff-inert-cr '    +# a^M# b'
  sum_has rules-diff-inert-bidi '    +# M-bM-^@M-.c'
  if [ "$(sed 1,4d "$sum" | grep -cvE '^(    .*)?$')" = 0 ]; then pass content/rules-diff-inert-lines; else fail content/rules-diff-inert-lines "a line of the diff is not indented: $(head -c 600 "$sum")"; fi
  awk 'BEGIN { for (i = 0; i < 12000; i++) print "# a line of a long comment, which says nothing at all" }' >>"$r/gate/leaks.toml"
  commit long
  rules_pr rules-diff-long 0 "$alone"
  sum_has rules-diff-long-cut 'The diff below is cut at 500000 bytes'
  if [ "$(wc -c <"$sum")" -lt 501000 ]; then pass content/rules-diff-long-size; else fail content/rules-diff-long-size "the summary holds $(wc -c <"$sum") bytes"; fi

  # A root .gitleaks.toml, when it is the rules file, changes as a named one does: alone, in place, and scanned
  # by the rules it replaces. hatch reads its text under another name, as gitleaks's own rules skip its path.
  root="the secrets rules change here, in .gitleaks.toml, and this check does not hold them: they need a reviewer's verdict that names the file"
  root_repo() { # root_repo: a repository whose base holds a root .gitleaks.toml, the canary rule
    new_repo
    printf "[extend]\nuseDefault = true\n\n[[rules]]\nid = \"content-canary\"\nregex = '''%s[0-9]{8}'''\n" "$word" >"$r/.gitleaks.toml"
    printf 'base\n' >"$r/a.txt"
    commit base
    base=$c
  }
  loosen_root() { printf "\n[[allowlists]]\ndescription = \"looser\"\nregexes = ['''%s''']\n" "$word" >>"$r/.gitleaks.toml"; }
  root_repo
  loosen_root
  commit looser
  looser=$c
  rules_pr rules-root-alone 0 "::warning title=secrets rules::$root" SECRETS_CONFIG=.gitleaks.toml
  sum_has rules-root-alone-summary "$root"
  sum_has rules-root-alone-diff '    +description = "looser"'
  rules_pr rules-root-alone-by-the-old 0 "with the rules of .gitleaks.toml at $base" SECRETS_CONFIG=.gitleaks.toml
  rules_pr rules-root-unread red "and no reviewer reads this range" SECRETS_CONFIG=.gitleaks.toml RULES_ALONE=
  expect rules-root-push 0 "with the rules of .gitleaks.toml at $base" -- env EVENT=push BEFORE="$base" SHA="$c" RULES_ALONE=reviewed bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  printf 'more\n' >>"$r/a.txt"
  commit beside
  rules_pr rules-root-and-file red "changed beside the rules file: a.txt" SECRETS_CONFIG=.gitleaks.toml
  # A secret in it, which its new allowance would let by, and one gitleaks's own rules find.
  for secret in "${word}12345678|content-canary" "$token|github-pat"; do
    git -C "$r" reset -q --hard "$looser"
    printf '# %s\n' "${secret%|*}" >>"$r/.gitleaks.toml"
    commit secret
    rules_pr "rules-root-secret (${secret#*|})" red "rule ${secret#*|} at .gitleaks.toml:" SECRETS_CONFIG=.gitleaks.toml
    sum_empty "rules-root-secret-summary (${secret#*|})"
  done
  git -C "$r" reset -q --hard "$looser"
  printf '\n[[rules]]\nid = "y"\nregex = "("\n' >>"$r/.gitleaks.toml"
  commit unreadable
  rules_pr rules-root-unreadable red "gitleaks cannot load the rules file .gitleaks.toml at $c" SECRETS_CONFIG=.gitleaks.toml
  sum_empty rules-root-unreadable-summary
  git -C "$r" reset -q --hard "$base"
  git -C "$r" rm -q .gitleaks.toml
  commit deleted
  rules_pr rules-root-deleted red "$c does not hold it as a regular file" SECRETS_CONFIG=.gitleaks.toml
  git -C "$r" reset -q --hard "$base"
  ln -sf a.txt "$r/.gitleaks.toml"
  commit linked
  rules_pr rules-root-linked red "$c does not hold it as a regular file" SECRETS_CONFIG=.gitleaks.toml

  # The first root .gitleaks.toml of a repository: a range that adds it and nothing else is green where a reviewer
  # reads it. It is scanned by gitleaks's own rules, never by the file it adds, whose own rule finds a line of it here.
  bare_repo() { # bare_repo: a repository whose base holds no rules file
    new_repo
    printf 'base\n' >"$r/a.txt"
    commit base
    base=$c
  }
  first_rules() { # first_rules: the rules file, with a rule of its own and an allowance for the planted token
    printf "[extend]\nuseDefault = true\n\n[[rules]]\nid = \"content-canary\"\nregex = '''%s[0-9]{8}'''\n\n[[allowlists]]\ndescription = \"first\"\nregexes = ['''%s''']\n# %s12345678\n" "$word" "$token_re" "$word" >"$r/.gitleaks.toml"
  }
  token_re="gh""p_[0-9a-f]{36}"
  first() { rules_pr "$@" SECRETS_CONFIG=.gitleaks.toml; }
  bare_repo
  first_rules
  commit added
  first rules-first 0 "::warning title=secrets rules::$root"
  sum_has rules-first-summary "$root"
  sum_has rules-first-diff '    +description = "first"'
  first rules-first-by-the-defaults 0 "there is no .gitleaks.toml at $base"
  first rules-first-unread red "and no reviewer reads this range" RULES_ALONE=
  sum_empty rules-first-unread-summary
  expect rules-first-push 0 "there is no .gitleaks.toml at $base" -- env EVENT=push BEFORE="$base" SHA="$c" RULES_ALONE=reviewed bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect rules-first-push-no-before red "the push names no earlier commit" -- env EVENT=push BEFORE=0000000000000000000000000000000000000000 SHA="$c" RULES_ALONE=reviewed bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  printf '# more\n' >>"$r/.gitleaks.toml"
  commit more
  first rules-first-two-commits 0 "::warning title=secrets rules::$root"

  # That the base holds none is git's own answer: each read of the base's tree that fails is red, and so is a
  # base whose tree is gone. With no read made to fail, the same git is green.
  # hatch gives git an environment of its own, so the stub holds its values in its text.
  mkdir -p "$scratch/failgit"
  real_git=$(command -v git)
  for nth in 0 1 2 3; do
    : >"$scratch/fail-count"
    printf '%s\n' '#!/usr/bin/env bash' \
      "if [ \"\$1 \$2\" = 'ls-tree $base' ]; then" \
      "  echo x >>'$scratch/fail-count'" \
      "  [ \"\$(grep -c x '$scratch/fail-count')\" != $nth ] || exit 128" \
      'fi' \
      "exec '$real_git' \"\$@\"" >"$scratch/failgit/git"
    chmod +x "$scratch/failgit/git"
    want=red says="the tree of $base cannot be read"
    [ "$nth" != 0 ] || want=0 says="there is no .gitleaks.toml at $base"
    first "rules-first-base-unread ($nth)" "$want" "$says" PATH="$scratch/failgit:$PATH"
  done
  tree=$(git -C "$r" rev-parse "$base^{tree}")
  mv "$r/.git/objects/${tree:0:2}/${tree:2}" "$scratch/tree-away"
  first rules-first-base-gone red "cannot be listed"
  mv "$scratch/tree-away" "$r/.git/objects/${tree:0:2}/${tree:2}"

  # A secret in the file, or in the commit's message, which the file's own allowance would let by.
  printf '# %s\n' "$token" >>"$r/.gitleaks.toml"
  commit secret
  first rules-first-secret red "rule github-pat at .gitleaks.toml:"
  sum_empty rules-first-secret-summary
  bare_repo
  first_rules
  commit "added $token"
  first rules-first-secret-message red "rule github-pat in commit $c"

  # Any other path in the range: in the same commit, in a later one, taken out again, and in an earlier one.
  bare_repo
  first_rules
  printf 'x\n' >"$r/x.txt"
  commit both
  first rules-first-and-file red "changed beside the rules file: x.txt"
  git -C "$r" reset -q --hard "$base"
  first_rules
  commit added
  printf 'x\n' >"$r/x.txt"
  commit file
  first rules-first-and-file-later red "changed beside the rules file: x.txt"
  expect rules-first-and-file-push red "changed beside the rules file: x.txt" -- env EVENT=push BEFORE="$base" SHA="$c" RULES_ALONE=reviewed bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  git -C "$r" rm -q x.txt
  commit file-out
  first rules-first-and-file-out red "changed beside the rules file: x.txt"
  git -C "$r" reset -q --hard "$base"
  first_rules
  git -C "$r" add -A
  git -C "$r" mv .gitleaks.toml rules.txt
  commit other-name
  git -C "$r" mv rules.txt .gitleaks.toml
  commit renamed
  first rules-first-renamed-in red "changed beside the rules file: rules.txt"

  # Added and deleted, and put back after that; added after a commit that lacks it; a link; a folder of that name.
  git -C "$r" reset -q --hard "$base"
  first_rules
  commit added
  git -C "$r" rm -q .gitleaks.toml
  commit deleted
  deleted=$c
  first rules-first-deleted red "$deleted does not hold it as a regular file"
  first_rules
  commit put-back
  first rules-first-put-back red "$deleted does not hold it as a regular file"
  git -C "$r" reset -q --hard "$base"
  commit empty
  empty=$c
  first_rules
  commit added
  first rules-first-after-empty red "$empty does not hold it as a regular file"
  git -C "$r" reset -q --hard "$base"
  ln -s a.txt "$r/.gitleaks.toml"
  commit linked
  first rules-first-linked red "$c does not hold it as a regular file"
  git -C "$r" reset -q --hard "$base"
  mkdir "$r/.gitleaks.toml"
  printf 'x\n' >"$r/.gitleaks.toml/x.toml"
  commit folder
  first rules-first-folder red "$c does not hold it as a regular file"

  # The file by another name is no rules file: one that holds gitleaks.toml is refused by hatch.
  for name in gitleaks.toml gate/.gitleaks.toml .gitleaks.toml.txt; do
    bare_repo
    first_rules
    mkdir -p "$r/gate"
    mv "$r/.gitleaks.toml" "$r/$name"
    commit other-name
    first "rules-first-other-name ($name)" red "holds gitleaks.toml"
    sum_empty "rules-first-other-name-summary ($name)"
  done

  # Rules the next scan could not read are red now.
  for new in 'extend|[extend]\npath = "x.toml"|is not useDefault = true or false' 'escape|title = "\\u0041"|it holds \u, \U or \x' \
    'toml|x = [|gitleaks cannot load the rules file .gitleaks.toml' "regex|[[rules]]\\nid = \"y\"\\nregex = \"(\"|gitleaks cannot load the rules file .gitleaks.toml"; do
    IFS='|' read -r name text says <<<"$new"
    bare_repo
    printf '%b\n' "$text" >"$r/.gitleaks.toml"
    commit unreadable
    first "rules-first-unreadable ($name)" red "$says"
    sum_empty "rules-first-unreadable-summary ($name)"
  done

  # A base that got a rules file of its own since the branch left it is not replaced unread.
  bare_repo
  git -C "$r" switch -q -c topic
  first_rules
  commit added
  topic=$c
  git -C "$r" switch -q main
  loosen_root
  commit base-rules
  base=$c
  c=$topic
  first rules-first-base-has-one red "and the base changed it too since this branch left it"
  # Merging in a main that only moved on brings nothing beside the file.
  bare_repo
  git -C "$r" switch -q -c topic
  first_rules
  commit added
  git -C "$r" switch -q main
  printf 'more\n' >"$r/later.txt"
  commit later
  base=$c
  git -C "$r" switch -q topic
  merge topic-takes-main main
  first rules-first-base-merged-in 0 "::warning title=secrets rules::$root"

  # Beside a named rules file it is refused, also when only a merge commit writes it.
  cfg_repo
  git -C "$r" switch -q -c topic
  printf 'x\n' >"$r/x.txt"
  commit topic
  git -C "$r" switch -q --detach "$base"
  merge root-in-merge topic
  loosen_root
  git -C "$r" add .gitleaks.toml
  git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q --amend --no-edit
  c=$(git -C "$r" rev-parse HEAD)
  rules_pr rules-root-in-merge red "$c adds or changes a root .gitleaks.toml, and the rules here are gate/leaks.toml"

  # The callers, with a tools.sh that gives the tools this suite has: go-lib's leaks and make-lib's scan
  # (go-lib/leaks.sh) let the change by, and tag-push's (go-lib/tag-push-leaks.sh) never does, whatever its
  # environment says.
  mkdir -p "$scratch/ci/content" "$scratch/ci/go-lib" "$scratch/tools/bin" "$scratch/records"
  cp content/secrets.sh "$scratch/ci/content/"
  cp go-lib/leaks.sh go-lib/tag-push-leaks.sh go-lib/tag-push-lib.sh go-lib/lib.sh go-lib/names.sh "$scratch/ci/go-lib/"
  printf '#!/usr/bin/env bash\n' >"$scratch/ci/content/tools.sh"
  ln -s "$(command -v "$hatch")" "$scratch/tools/bin/hatch"
  ln -s "$(command -v "$gitleaks")" "$scratch/tools/bin/gitleaks"
  cp "$base_rules" "$scratch/tools/gitleaks-base.toml"
  cfg_repo
  git -C "$r" update-ref refs/remotes/origin/main "$base"
  loosen
  commit looser
  git -C "$r" -c user.name=t -c user.email=t@example.invalid tag -a v1 -m v1
  expect rules-alone-leaks 0 "$alone" -- env -u RULES_ALONE EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$scratch/ci/go-lib/leaks.sh" "$scratch/tools"
  expect rules-alone-tag-push red "and no reviewer reads this range" -- env RULES_ALONE=reviewed DEFAULT_BRANCH=main TAGS='["v1"]' RECORDS_DIR="$scratch/records" SECRETS_CONFIG=gate/leaks.toml TOOLS="$scratch/tools" bash "$scratch/ci/go-lib/tag-push-leaks.sh"
  # The first .gitleaks.toml, through the same callers.
  bare_repo
  git -C "$r" update-ref refs/remotes/origin/main "$base"
  first_rules
  commit added
  git -C "$r" -c user.name=t -c user.email=t@example.invalid tag -a v1 -m v1
  expect rules-first-leaks 0 "$root" -- env -u RULES_ALONE -u SECRETS_CONFIG EVENT=pull_request BASE="$base" HEAD="$c" bash "$scratch/ci/go-lib/leaks.sh" "$scratch/tools"
  expect rules-first-tag-push red "and no reviewer reads this range" -- env -u SECRETS_CONFIG RULES_ALONE=reviewed DEFAULT_BRANCH=main TAGS='["v1"]' RECORDS_DIR="$scratch/records" TOOLS="$scratch/tools" bash "$scratch/ci/go-lib/tag-push-leaks.sh"

  # An annotated tag's own text, with the real tools: a token in it is red and not shown, on a commit main
  # holds and on one it does not, and in a tag it names; clean text is green. The token is made here.
  cfg_repo
  git -C "$r" update-ref refs/remotes/origin/main "$base"
  printf 'more\n' >"$r/more.txt"
  commit past
  past=$c
  tagged() { git -C "$r" -c user.name=t -c user.email=t@example.invalid -c tag.gpgsign=false -c advice.nestedTag=false tag -a "$1" -m "$2" "$3"; }
  tag_push() { # tag_push <case> <want> <says> <tag>
    expect "$1" "$2" "$3" -- env DEFAULT_BRANCH=main TAGS="[\"$4\"]" RECORDS_DIR="$scratch/records" SECRETS_CONFIG=gate/leaks.toml TOOLS="$scratch/tools" bash "$scratch/ci/go-lib/tag-push-leaks.sh"
  }
  tagged held-clean fine "$base"
  tagged held-token "${word}12345678" "$base"
  tagged held-names-token fine held-token
  tagged past-clean fine "$past"
  tagged past-token "${word}12345678" "$past"
  held_id=$(git -C "$r" rev-parse refs/tags/held-token)
  past_id=$(git -C "$r" rev-parse refs/tags/past-token)
  tag_push tag-text-held-clean 0 "and the text of the tag object" held-clean
  tag_push tag-text-held red "rule content-canary in tag $held_id" held-token
  tag_push tag-text-held-named red "rule content-canary in tag $held_id" held-names-token
  tag_push tag-text-past-clean 0 "and the text of the tag object" past-clean
  tag_push tag-text-past red "rule content-canary in tag $past_id" past-token
  shown=$(cd "$r" && RUNNER_TEMP="$scratch" DEFAULT_BRANCH=main TAGS='["past-token"]' RECORDS_DIR="$scratch/records" SECRETS_CONFIG=gate/leaks.toml TOOLS="$scratch/tools" bash "$scratch/ci/go-lib/tag-push-leaks.sh" 2>&1) || true
  if grep -qF "in tag $past_id" <<<"$shown" && ! grep -qF "${word}12345678" <<<"$shown"; then
    pass content/tag-text-not-shown
  else
    fail content/tag-text-not-shown "the finding is missing, or the text it found is in the log"
  fi
  expect tag-object-short red "the tag's object is not a full id" -- env TAG_OBJECT=abc123 EVENT=pull_request BASE="$base" HEAD="$past" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect tag-object-commit red "$past is not an annotated tag in the clone" -- env TAG_OBJECT="$past" EVENT=pull_request BASE="$base" HEAD="$past" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  if grep -qx '          RULES_ALONE: reviewed' .github/workflows/content.yml; then pass content/wf-rules-alone; else fail content/wf-rules-alone "content.yml's secrets step does not set RULES_ALONE: reviewed"; fi

  # The name is a slash path below the top: no .., no leading or trailing /, no empty or . part, no
  # character but letters, digits, '.', '_', '-' and '/', and no name holding gitleaks.toml but the
  # root's. Each is refused before git reads anything.
  for bad in ../leaks.toml gate/../leaks.toml /etc/leaks.toml gate/ gate//leaks.toml ./leaks.toml gate/./leaks.toml .. . 'gate/le aks.toml' 'gate/*.toml' ':(glob)gate'; do
    expect "secrets-config-path ($bad)" red "secrets-config '$bad'" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG="$bad" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  done
  for bad in gate/.gitleaks.toml gate/GitLeaks.toml; do
    expect "secrets-config-name ($bad)" red "holds gitleaks.toml" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG="$bad" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  done
  expect secrets-config-empty red "secrets-config is empty" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG= bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  # make-lib names the setting leaks-config: a refusal names the caller's own setting.
  expect leaks-config-empty red "leaks-config is empty" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG= CONFIG_SETTING=leaks-config bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect leaks-config-path red "leaks-config '../x'" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=../x CONFIG_SETTING=leaks-config bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  expect config-setting-bad red "CONFIG_SETTING 'a;b' is not a setting name" -- env EVENT=pull_request BASE="$base" HEAD="$c" CONFIG_SETTING='a;b' bash "$sec" "$hatch" "$gitleaks" "$base_rules"

  # A link is never followed, at the base: the named file as a link, a folder above it as a link out of
  # the tree, and a root .gitleaks.toml that is a link.
  link_repo() { # link_repo <link path> <target>: a base whose <link path> is a link to <target>
    new_repo
    printf 'base\n' >"$r/a.txt"
    mkdir -p "$r/$(dirname "$1")" "$r/real"
    printf '[extend]\nuseDefault = true\n' >"$r/real/leaks.toml"
    ln -s "$2" "$r/$1"
    commit base
    base=$c
    printf 'more\n' >>"$r/a.txt"
    commit more
  }
  link_repo gate/leaks.toml ../real/leaks.toml
  expect secrets-config-link red "is no regular file at $base (mode 120000)" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  link_repo gate /etc
  expect secrets-config-folder-link red "is under gate, which $base holds as no folder (mode 120000)" -- env EVENT=pull_request BASE="$base" HEAD="$c" SECRETS_CONFIG=gate/leaks.toml bash "$sec" "$hatch" "$gitleaks" "$base_rules"
  link_repo .gitleaks.toml real/leaks.toml
  expect secrets-config-root-link red "the rules file .gitleaks.toml is no regular file at $base (mode 120000)" -- env EVENT=pull_request BASE="$base" HEAD="$c" bash "$sec" "$hatch" "$gitleaks" "$base_rules"
fi

# gitleaks-base.toml is gitleaks's own config/gitleaks.toml, as tools.sh fetched it beside, with lines
# taken out and one entry put in: every rule still there, and no allowance by path left outside a comment
# but that entry's. The entry is written here from public-text's two expressions, so the copy in
# content/gosum-allowance.toml is red when either differs from them by a character.
default_rules="$(dirname "${base_rules:-.}")/gitleaks-default.toml"
gosum_path=$(sed -n 's,^export const gosumPath = /\(.*\)/;$,\1,p' public-text/check.mjs)
gosum_line=$(sed -n "s,^regexes = \\['''\\(.*\\)'''\\]\$,\\1,p" public-text/gitleaks-gosum.toml)
{
  printf '%s\n' '[[rules.allowlists]]' 'description = "one whole Go checksum line in a go.sum, go.work.sum or tools .sum file"' 'condition = "AND"' 'regexTarget = "line"'
  printf "%s = ['''%s''']\n" paths "$gosum_path" regexes "$gosum_line"
} >"$scratch/gosum.want"
grep -v '^#' content/gosum-allowance.toml >"$scratch/gosum.got" || true
if [ -n "$gosum_path" ] && [ -n "$gosum_line" ] && cmp -s "$scratch/gosum.want" "$scratch/gosum.got"; then pass content/secrets-gosum-same
else fail content/secrets-gosum-same "content/gosum-allowance.toml is not public-text's path and line under one AND: $(diff "$scratch/gosum.want" "$scratch/gosum.got" | tr '\n' ' ')"; fi

# base_less <rules>: the rules less that entry, taken out once, by its exact text, under generic-api-key alone.
base_less() {
  awk 'FNR == NR { want = want $0 "\n"; wants++; next }
    { line[++n] = $0 }
    END {
      for (i = 1; i <= n; i++) {
        if (line[i] == "[[rules]]") id = ""
        if (line[i] ~ /^id = /) id = line[i]
        text = ""
        if (!done && id == "id = \"generic-api-key\"") for (j = i; j < i + wants; j++) text = text line[j] "\n"
        if (text == want && line[i + wants] ~ /^(\[.*)?$/) { done = 1; i += wants - 1 } else print line[i]
      }
    }' "$scratch/gosum.want" "$1"
}
# The three guards, each green (0) on rules that hold that entry and no other: tools.sh's own, that no line but
# it is added to gitleaks's, and that no allowance by path but it is left.
guard_tools() { awk -f content/gitleaks-base-check.awk content/gosum-allowance.toml "$1"; }
guard_deletions() {
  base_less "$1" >"$scratch/less"
  # diff to a file: diff is 1 when the two differ, which they do, and grep -q on a pipe can end it early.
  diff "$default_rules" "$scratch/less" >"$scratch/base.diff" || true
  ! grep -q '^>' "$scratch/base.diff"
}
guard_paths() {
  base_less "$1" >"$scratch/less"
  ! awk '!/^#/ && /paths/ { found = 1 } END { exit !found }' "$scratch/less"
}
if [ -z "$base_rules" ] || [ ! -f "$base_rules" ] || [ ! -f "$default_rules" ]; then
  fail content/secrets-base "no gitleaks-base.toml with gitleaks-default.toml beside it: run content/tools.sh <dir> gitleaks"
else
  if guard_tools "$base_rules" >/dev/null; then pass content/secrets-base-check; else fail content/secrets-base-check "$(guard_tools "$base_rules" | tr '\n' ' ')"; fi
  if guard_deletions "$base_rules"; then pass content/secrets-base-deletions
  else fail content/secrets-base-deletions "gitleaks-base.toml holds a line gitleaks's own rules do not, other than the checksum line's allowance"; fi
  if [ "$(grep -c '^\[\[rules\]\]$' "$base_rules")" = "$(grep -c '^\[\[rules\]\]$' "$default_rules")" ] && [ "$(grep -c '^\[\[rules\]\]$' "$base_rules")" -gt 0 ]; then
    pass content/secrets-base-all-rules
  else fail content/secrets-base-all-rules "gitleaks-base.toml does not hold each of gitleaks's own rules"; fi
  if guard_paths "$base_rules"; then pass content/secrets-base-no-paths
  else fail content/secrets-base-no-paths "gitleaks-base.toml holds a paths allowance other than the checksum line's"; fi

  # Each guard is red on the entry with a second one beside it, with its condition gone, with one more path in
  # its list, with one more line in it, and under another rule. want is that entry as one string.
  base_break() { # base_break <case> <awk program over the rules, want the entry, less the rules without it>
    awk -v wantfile="$scratch/gosum.want" 'BEGIN { while ((getline l < wantfile) > 0) want = want l "\n" } '"$2" "$3" >"$scratch/broken.toml"
    if cmp -s "$scratch/broken.toml" "$base_rules"; then fail "content/secrets-base-broken ($1)" "the break changed nothing"; return; fi
    local g
    for g in guard_tools guard_deletions guard_paths; do
      if "$g" "$scratch/broken.toml" >/dev/null; then fail "content/secrets-base-broken ($1, $g)" "green on rules that hold it"
      else pass "content/secrets-base-broken ($1, $g)"; fi
    done
  }
  base_less "$base_rules" >"$scratch/without.toml"
  second="[[rules.allowlists]]\\npaths = ['''second''']"
  base_break second-entry '{ print } /^regexes = .*h1:/ { print "'"$second"'" }' "$base_rules"
  base_break no-condition '/^condition = "AND"$/ { next } { print }' "$base_rules"
  base_break second-path "/^paths = / { sub(/'''\\]\$/, \"''', '''second''']\") } { print }" "$base_rules"
  base_break second-line "{ print } /^regexes = .*h1:/ { print \"paths = ['''second''']\" }" "$base_rules"
  base_break other-rule '/^\[\[rules\]\]$/ && ++n == 2 { printf "%s\n", want } { print }' "$scratch/without.toml"
  # An entry that is gone or there twice is red in tools.sh's guard.
  for g in without twice; do
    if [ "$g" = twice ]; then awk -v wantfile="$scratch/gosum.want" 'BEGIN { while ((getline l < wantfile) > 0) want = want l "\n" } { print } /^regexes = .*h1:/ { printf "%s", want }' "$base_rules" >"$scratch/twice.toml"; fi
    if guard_tools "$scratch/$g.toml" >/dev/null; then fail "content/secrets-base-check ($g)" "green"; else pass "content/secrets-base-check ($g)"; fi
  done

  # gitleaks-base.awk writes nothing and is red when generic-api-key is not there exactly once, with an
  # allowance to put the entry before, or the entry is not given.
  base_refused() { # base_refused <case> <allowance> <gitleaks's rules>
    local status=0
    awk -f content/gitleaks-base.awk "$2" "$3" >"$scratch/refused.toml" 2>"$scratch/refused.err" || status=$?
    if [ "$status" != 0 ] && [ ! -s "$scratch/refused.toml" ] && grep -qF 'no rules written' "$scratch/refused.err"; then pass "content/secrets-base-refused ($1)"
    else fail "content/secrets-base-refused ($1)" "exit $status, $(wc -l <"$scratch/refused.toml") lines written"; fi
  }
  sed 's/^id = "generic-api-key"$/id = "another"/' "$default_rules" >"$scratch/d-none.toml"
  { cat "$default_rules"; printf '\n[[rules]]\nid = "generic-api-key"\nregex = "x"\n'; } >"$scratch/d-twice.toml"
  printf '[[rules]]\nid = "generic-api-key"\nregex = "x"\n\n[[rules]]\nid = "b"\nregex = "y"\n[[rules.allowlists]]\nregexes = ["z"]\n' >"$scratch/d-bare.toml"
  printf '# a comment\n' >"$scratch/none.toml"
  base_refused no-rule content/gosum-allowance.toml "$scratch/d-none.toml"
  base_refused two-rules content/gosum-allowance.toml "$scratch/d-twice.toml"
  base_refused no-place content/gosum-allowance.toml "$scratch/d-bare.toml"
  base_refused no-entry "$scratch/none.toml" "$default_rules"
fi
# tools.sh writes the rules by the one script and holds them to the other, each red when it is.
if [ "$(grep -c '^		awk -f "$here/gitleaks-base.*\.awk" "$here/gosum-allowance.toml" .*||$' content/tools.sh)" = 2 ]; then pass content/secrets-base-tools
else fail content/secrets-base-tools "content/tools.sh does not run gitleaks-base.awk and gitleaks-base-check.awk, each with a refusal"; fi

# ---------------------------------------------------------------------------------------------------
# plan.sh: secrets runs on every change, even when changes says skip; only secrets-range turns it off.

plan="$here/content/plan.sh"
new_repo
# plan_case <case> <want: validate links secrets skipped, one line> <NAME=value...>
plan_case() {
  local name=$1 want=$2 got
  shift 2
  got=$(cd "$r" && env -u GITHUB_OUTPUT "$@" bash "$plan" 2>&1 | awk -F= '/^(validate|links|secrets|skipped)=/ { printf "%s%s", sep, $2; sep = " " }') || true
  if [ "$got" = "$want" ]; then pass "content/$name"; else fail "content/$name" "want '$want', got '$got'"; fi
}
plan_case plan-code 'true true true ["extra-check","js"]' SKIP=false LINKS=true SECRETS=true VALIDATE=v
plan_case plan-non-code 'false false true ["validate","links","extra-check","js"]' SKIP=true LINKS=true SECRETS=true VALIDATE=v
plan_case plan-secrets-off 'false false false ["validate","links","secrets","extra-check","js"]' SKIP=true LINKS=true SECRETS=false VALIDATE=v
plan_case plan-links-off 'true false true ["links","extra-check","js"]' SKIP=false LINKS=false SECRETS=true VALIDATE=v
expect plan-no-validate red "the validate setting is empty" -- env SKIP=false LINKS=true SECRETS=true VALIDATE=' ' bash "$plan"
expect plan-bad-skip red "changes gave skip 'maybe'" -- env SKIP=maybe LINKS=true SECRETS=true VALIDATE=v bash "$plan"
# validate-minutes: a whole number from 1 to 90, refused and never cut to the nearest allowed value.
expect plan-minutes-default 0 "content: validate true" -- env -u VALIDATE_MINUTES -u GITHUB_OUTPUT SKIP=false LINKS=true SECRETS=true VALIDATE=v bash "$plan"
for ok in 1 90; do
  expect "plan-minutes ($ok)" 0 "content: validate true" -- env -u GITHUB_OUTPUT VALIDATE_MINUTES="$ok" SKIP=false LINKS=true SECRETS=true VALIDATE=v bash "$plan"
done
for bad in 0 91 30.5 -1; do
  expect "plan-minutes-refused ($bad)" red "content::validate-minutes is '$bad', which is not a whole number from 1 to 90" -- \
    env -u GITHUB_OUTPUT VALIDATE_MINUTES="$bad" SKIP=false LINKS=true SECRETS=true VALIDATE=v bash "$plan"
done
# content.yml holds the job validate, and no other, to the input, whose default is 30, and hands it to plan.sh.
minutes_wiring() {
  awk '/^      [a-z-]+:$/ { input = $1 } /^  [a-z-]+:$/ { job = $1 }
    input == "validate-minutes:" && /^        (type|default):/ { print $1 $2 }
    /timeout-minutes:.*validate-minutes/ { sub(/^ +/, ""); print job " " $0 }
    /VALIDATE_MINUTES:/ { sub(/^ +/, ""); print job " " $0 }' "$here/.github/workflows/content.yml"
}
want='type:number
default:30
changes: VALIDATE_MINUTES: ${{ inputs.validate-minutes }}
validate: timeout-minutes: ${{ inputs.validate-minutes }}'
if [ "$(minutes_wiring)" = "$want" ]; then pass content/wf-validate-minutes; else fail content/wf-validate-minutes "validate-minutes is not wired as it should be: $(minutes_wiring | tr '\n' ' ')"; fi

# extra_case <case> <want: extra-check extra, two lines> <NAME=value...>: plan.sh's extra-check switch and matrix.
extra_case() {
  local name=$1 want=$2 got
  shift 2
  got=$(cd "$r" && env -u GITHUB_OUTPUT "$@" bash "$plan" 2>&1 | awk -F= '/^(extra-check|extra)=/ { printf "%s%s", sep, $2; sep = " " }') || true
  if [ "$got" = "$want" ]; then pass "content/$name"; else fail "content/$name" "want '$want', got '$got'"; fi
}
xs='["lint",{"task":"cross","paths":["tools/**"],"timeout":4}]'
extra_case plan-extra-code 'true [{"task":"lint","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":""}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS="$xs" CHECKS='{"extra-check:cross":false}'
extra_case plan-extra-paths 'true [{"task":"lint","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":""},{"task":"cross","run":"","runner":"ubuntu-latest","minutes":4,"job-minutes":14,"go":"","node":""}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS="$xs" CHECKS='{"extra-check:cross":true}'
extra_case plan-extra-docs-only 'true [{"task":"cross","run":"","runner":"ubuntu-latest","minutes":4,"job-minutes":14,"go":"","node":""}]' SKIP=true LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS="$xs" CHECKS='{"extra-check:cross":true}'
# content.yml: the step that runs the check has the entry's minutes and counts its deadline from them, the job the
# plan's job-minutes.
extra_wiring() { # $1 the workflow
  awk '/^  [a-z-]+:$/ { job = $1 } job == "extra-check:" && /^      - / { step = $0 }
    job == "extra-check:" && /^    timeout-minutes:/ { print "job " $2 $3 $4 }
    job == "extra-check:" && step ~ /name: the check$/ && /^ +(timeout-minutes|MINUTES):/ { print $1 " " $2 $3 $4 }' "$1"
}
want='job ${{matrix.job-minutes}}
timeout-minutes: ${{matrix.minutes}}
MINUTES: ${{matrix.minutes}}'
if [ "$(extra_wiring "$here/.github/workflows/content.yml")" = "$want" ]; then pass content/wf-extra-minutes; else fail content/wf-extra-minutes "the extra-check job's limits are not wired as they should be: $(extra_wiring "$here/.github/workflows/content.yml" | tr '\n' ' ')"; fi
extra_case plan-extra-none 'false []' SKIP=false LINKS=true SECRETS=true VALIDATE=v
# An entry's toolchain files ride in its matrix row, as go and node, and "" when it names none.
tc='[{"task":"checkers","go-version-file":"m/go.mod"},{"task":"nodes","node-version-file":".node-version"},{"task":"both","go-version-file":"m/go.mod","node-version-file":".node-version"}]'
extra_case plan-extra-toolchain 'true [{"task":"checkers","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"m/go.mod","node":""},{"task":"nodes","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":".node-version"},{"task":"both","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"m/go.mod","node":".node-version"}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS="$tc" CHECKS='{}'

# extra.sh: the extra-checks setting, refused before a job runs; each path a line of whole-tree checks.
extra="$here/content/extra.sh"
new_repo
expect extra-off 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS= bash "$extra"
expect extra-paths 0 "extra-check:cross tools/**" -- env -u GITHUB_OUTPUT EXTRA_CHECKS="$xs" bash "$extra"
expect extra-not-a-list red "content: refused: extra-checks is not a JSON list" -- env EXTRA_CHECKS='lint' bash "$extra"
expect extra-flag red "content: refused: extra-checks holds an entry that is not a task's name" -- env EXTRA_CHECKS='["--help"]' bash "$extra"
expect extra-system red "content: refused: extra-checks names a system that" -- env EXTRA_CHECKS='[{"task":"a","systems":["windows-latest"]}]' bash "$extra"
expect extra-timeout red "content: refused: extra-checks holds a timeout" -- env EVENT_NAME= EXTRA_CHECKS='[{"task":"a","timeout":11}]' bash "$extra"
# The most minutes: 60 in a run started by hand, 10 on any other event and on none.
expect extra-timeout-by-hand 0 "" -- env -u GITHUB_OUTPUT EVENT_NAME=workflow_dispatch EXTRA_CHECKS='[{"task":"a","timeout":60}]' bash "$extra"
expect extra-timeout-by-hand-over red "from 1 to 60" -- env EVENT_NAME=workflow_dispatch EXTRA_CHECKS='[{"task":"a","timeout":61}]' bash "$extra"
for ev in pull_request push ''; do
  expect "extra-timeout-event ($ev)" red "from 1 to 10" -- env EVENT_NAME="$ev" EXTRA_CHECKS='[{"task":"a","timeout":11}]' bash "$extra"
done
extra_case plan-extra-hour 'true [{"task":"a","run":"","runner":"ubuntu-latest","minutes":60,"job-minutes":70,"go":"","node":""}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS='[{"task":"a","timeout":60}]' CHECKS='{}'
# content.yml: the step extra-checks is handed the event, and the step validate, and no other, its check run's id.
env_lines() { # $1 the workflow
  awk '/^  [a-z-]+:$/ { job = $1 } /^      - / { step = $0; sub(/^ +- /, "", step) }
    /^        name: / && step ~ /^id: / { step = $0; sub(/^ +/, "", step) }
    (/^ +EVENT_NAME:/ && step == "name: extra-checks") || /^ +CI_JOB_ID:/ { sub(/^ +/, ""); print job " " step " " $0 }' "$1"
}
want='changes: name: extra-checks EVENT_NAME: ${{ github.event_name }}
validate: name: validate CI_JOB_ID: ${{ job.check_run_id }}'
if [ "$(env_lines "$here/.github/workflows/content.yml")" = "$want" ]; then pass content/wf-event-and-job-id; else fail content/wf-event-and-job-id "the event and the check run's id are not handed over as they should be: $(env_lines "$here/.github/workflows/content.yml" | tr '\n' ' ')"; fi
expect extra-toolchain-ok 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS="$tc" bash "$extra"
for bad in '/etc/go.mod' '../go.mod' 'a/../go.mod' './go.mod' 'a//go.mod' 'a b/go.mod' '-x/go.mod' 'a/' ''; do
  [ -n "$bad" ] || continue
  expect "extra-toolchain-path ($bad)" red "content: refused: extra-checks holds a go-version-file or node-version-file that is not a path" -- \
    env EXTRA_CHECKS="$(jq -cn --arg p "$bad" '[{task: "a", "go-version-file": $p}]')" bash "$extra"
  expect "extra-toolchain-node-path ($bad)" red "content: refused: extra-checks holds a go-version-file or node-version-file that is not a path" -- \
    env EXTRA_CHECKS="$(jq -cn --arg p "$bad" '[{task: "a", "node-version-file": $p}]')" bash "$extra"
done
expect extra-toolchain-type red "content: refused: extra-checks is not a JSON list" -- env EXTRA_CHECKS='[{"task":"a","go-version-file":7}]' bash "$extra"

# run: a script of the repository in place of a task, exclusive with task; tools-file: not with an entry's toolchain files.
extra_case plan-extra-run 'true [{"task":"bin/lint.sh","run":"bin/lint.sh","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":""}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS='[{"run":"bin/lint.sh"}]' CHECKS='{}'
expect extra-run-ok 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS='[{"run":"bin/lint.sh","paths":["bin/**"]}]' bash "$extra"
expect extra-run-and-task red "content: refused: extra-checks holds an entry with both task and run" -- env EXTRA_CHECKS='[{"task":"a","run":"b.sh"}]' bash "$extra"
for bad in '/etc/x.sh' '../x.sh' 'a/../x.sh' './x.sh' 'a//x.sh' 'a b.sh' '-x.sh'; do
  expect "extra-run-path ($bad)" red "content: refused: extra-checks holds a run that is not a path" -- \
    env EXTRA_CHECKS="$(jq -cn --arg p "$bad" '[{run: $p}]')" bash "$extra"
done
expect extra-run-args red "content: refused: extra-checks holds a run that is not a path" -- env EXTRA_CHECKS='[{"run":"x.sh --fix"}]' bash "$extra"
expect extra-run-go-lib red "extra-checks holds run, which only content.yml takes" -- \
  bash -c '. "$1/go-lib/lib.sh"; extra_checks_refusal "$2" "[\"ubuntu-latest\"]" checks-os' _ "$here" '[{"run":"x.sh"}]'
expect tools-file-ok 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS='["a"]' TOOLS_FILE=tools.yaml bash "$extra"
expect tools-file-with-go red "content: refused: tools-file is set, and extra-checks holds go-version-file or node-version-file" -- env EXTRA_CHECKS="$tc" TOOLS_FILE=tools.yaml bash "$extra"
for bad in '/etc/t.yaml' '../t.yaml' './t.yaml' 'a b.yaml' '-t.yaml'; do
  expect "tools-file-path ($bad)" red "content: refused: tools-file," -- env EXTRA_CHECKS='[]' TOOLS_FILE="$bad" bash "$extra"
done

# go-lib.yml's extra-checks refuse the two fields: its toolchain is pinned already.
# shellcheck disable=SC2016 # the inner shell's own $1 and $2
expect extra-toolchain-go-lib red "extra-checks holds go-version-file or node-version-file, which only content.yml takes" -- \
  bash -c '. "$1/go-lib/lib.sh"; extra_checks_refusal "$2" "[\"ubuntu-latest\"]" checks-os' _ "$here" "$tc"

# artifact: the folder an entry's job uploads. Its row carries the folder and the artifact's name; a row
# without one is as it was. The path is refused as text before a job runs, and so are two of one name.
extra_case plan-extra-artifact 'true [{"task":"bin/a.sh","run":"bin/a.sh","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":"","artifact":"dist/out","artifact-name":"extra-bin-a.sh-ubuntu-latest"},{"task":"a:b","run":"","runner":"ubuntu-latest","minutes":10,"job-minutes":20,"go":"","node":""}]' SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS='[{"run":"bin/a.sh","artifact":"dist/out"},"a:b"]' CHECKS='{}'
expect extra-artifact-ok 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS='[{"task":"a","artifact":"dist/.out"},{"run":"b.sh","artifact":"dist/.out"}]' bash "$extra"
for bad in '""' '"."' '"./a"' '".."' '"../a"' '"a/../b"' '"/a"' '"-a"' '"a/"' '"a//b"' '"a b"' '"a*"' '"a\nb"' '".git"' '".git/a"' '"a/.GIT"' 7 false null '["a"]'; do
  expect "extra-artifact-path ($bad)" red "content: refused: extra-checks holds an artifact, " -- env EXTRA_CHECKS="[{\"task\":\"a\",\"artifact\":$bad}]" bash "$extra"
done
expect extra-artifact-one-name red "content: refused: extra-checks holds two entries whose artifact would have one name, extra-a-b-ubuntu-latest" -- \
  env EXTRA_CHECKS='[{"task":"a:b","artifact":"x"},{"task":"a/b","artifact":"y"}]' bash "$extra"
expect extra-artifact-one-name-without 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS='[{"task":"a:b","artifact":"x"},{"task":"a/b"}]' bash "$extra"
expect extra-artifact-bare red "content: refused: extra-checks is not a JSON list" -- env EXTRA_CHECKS='[{"artifact":"x"}]' bash "$extra"
# go-lib.yml and go-nightly.yml refuse the field by its name.
for night in false true; do
  expect "extra-artifact-go-lib (nightly $night)" red "go-lib: refused: extra-checks holds artifact, which only content.yml takes" -- \
    env NIGHTLY="$night" OS_PR='["ubuntu-latest"]' CHECKS_OS='["ubuntu-latest"]' EXTRA_CHECKS='[{"task":"a","artifact":"x"}]' bash "$here/go-lib/settings.sh"
done

# artifact-check.sh: the folder as the script left it, read before the upload.
# artifact_case <case> <want: 0 or red> <line> <script that makes the folder, run at the checkout's root>
artifact_case() {
  new_repo
  (cd "$r" && bash -c "$4")
  expect "artifact-$1" "$2" "$3" -- env JOB=j ARTIFACT=out/a bash "$here/content/artifact-check.sh"
}
artifact_case files 0 "holds 3 files" 'mkdir -p out/a/b; echo 1 >out/a/1; echo 2 >out/a/b/2; echo 3 >out/a/.3'
artifact_case link-inside 0 "holds 1 files" 'mkdir -p out/a/b; echo 1 >out/a/b/1; ln -s b/1 out/a/1'
artifact_case folder-link-inside 0 "holds 1 files" 'mkdir -p out real; echo 1 >real/1; ln -s ../real out/a'
artifact_case missing red "is not there after the script" 'mkdir out'
artifact_case a-file red "is not there after the script, or is not a folder" 'mkdir out; echo 1 >out/a'
artifact_case empty red "holds no file" 'mkdir -p out/a'
artifact_case empty-folders red "holds no file" 'mkdir -p out/a/b/c'
artifact_case folder-link-out red "is a link out of the repository's checkout" 'mkdir out; o=$(mktemp -d "${TMPDIR:-/tmp}/out.XXXXXX"); echo 1 >"$o/1"; ln -s "$o" out/a'
artifact_case folder-link-root red "is a link out of the repository's checkout" 'mkdir out; ln -s .. out/a'
artifact_case parent-link-git red "leads into .git" 'mkdir -p .git/a; echo 1 >.git/a/1; ln -s .git out'
artifact_case link-out red "holds 1, a link that leads out of it" 'mkdir -p out/a; echo 1 >out/1; echo 2 >out/a/2; ln -s ../1 out/a/1'
artifact_case link-out-absolute red "a link that leads out of it" 'mkdir -p out/a; echo 2 >out/a/2; ln -s /etc/hosts out/a/hosts'
artifact_case link-out-folder red "a link that leads out of it" 'mkdir -p out/a/b; echo 2 >out/a/2; ln -s ../../../.git out/a/b/g'
artifact_case link-out-chain red "a link that leads out of it" 'mkdir -p out/a; echo 1 >out/1; echo 2 >out/a/2; ln -s ../1 out/a/x; ln -s x out/a/y'
artifact_case link-to-nothing red "a link to nothing" 'mkdir -p out/a; echo 2 >out/a/2; ln -s gone out/a/x'
artifact_case sibling-prefix red "a link that leads out of it" 'mkdir -p out/a out/ab; echo 1 >out/ab/1; echo 2 >out/a/2; ln -s ../ab/1 out/a/x'
artifact_case git-inside red "a repository's own folder or file" 'mkdir -p out/a/r/.git; echo 1 >out/a/r/.git/config'
artifact_case pipe red "is not a file, a folder or a link" 'mkdir -p out/a; echo 1 >out/a/1; mkfifo out/a/p'

# input-artifact and input-sha256: both or neither, a plain name, 64 lowercase hex digits; refused before a
# job runs. The row of an entry that takes a file carries both.
sum=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
extra_case plan-extra-input "true [{\"task\":\"a\",\"run\":\"\",\"runner\":\"ubuntu-latest\",\"minutes\":10,\"job-minutes\":20,\"go\":\"\",\"node\":\"\",\"input-artifact\":\"proofs\",\"input-sha256\":\"$sum\"},{\"task\":\"b\",\"run\":\"\",\"runner\":\"ubuntu-latest\",\"minutes\":10,\"job-minutes\":20,\"go\":\"\",\"node\":\"\"}]" SKIP=false LINKS=true SECRETS=true VALIDATE=v EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":\"proofs\",\"input-sha256\":\"$sum\"},\"b\"]" CHECKS='{}'
expect extra-input-ok 0 "" -- env -u GITHUB_OUTPUT EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":\"extra-x.sh-ubuntu-latest\",\"input-sha256\":\"$sum\"},{\"run\":\"b.sh\",\"input-artifact\":\"extra-x.sh-ubuntu-latest\",\"input-sha256\":\"$sum\"}]" bash "$extra"
for one in '"input-artifact":"p"' "\"input-sha256\":\"$sum\""; do
  expect "extra-input-alone (${one%%:*})" red "content: refused: extra-checks holds an entry with one of input-artifact and input-sha256 alone" -- env EXTRA_CHECKS="[{\"task\":\"a\",$one}]" bash "$extra"
done
for bad in '""' '"."' '".."' '"-a"' '"a/b"' '"a b"' '"a*"' '"a\nb"' 7 null; do
  expect "extra-input-name ($bad)" red "content: refused: extra-checks holds an input-artifact, " -- env EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":$bad,\"input-sha256\":\"$sum\"}]" bash "$extra"
done
for bad in '""' "\"${sum%?}\"" "\"${sum}0\"" "\"${sum%?}A\"" "\"${sum%?}g\"" "\"sha256:$sum\"" 7; do
  expect "extra-input-sha ($bad)" red "content: refused: extra-checks holds an input-sha256, " -- env EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":\"p\",\"input-sha256\":$bad}]" bash "$extra"
done
# One task's fields are one entry's: two entries of a task are refused, so neither takes the other's file.
expect extra-input-one-task red "content: refused: extra-checks names a task twice on one system" -- \
  env EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":\"p\",\"input-sha256\":\"$sum\"},\"a\"]" bash "$extra"
for night in false true; do
  expect "extra-input-go-lib (nightly $night)" red "go-lib: refused: extra-checks holds input-artifact or input-sha256, which only content.yml takes" -- \
    env NIGHTLY="$night" OS_PR='["ubuntu-latest"]' CHECKS_OS='["ubuntu-latest"]' EXTRA_CHECKS="[{\"task\":\"a\",\"input-artifact\":\"p\",\"input-sha256\":\"$sum\"}]" bash "$here/go-lib/settings.sh"
done

# validate-artifact and validate-artifact-name, and one name twice in a call.
expect validate-artifact-ok 0 "" -- env -u GITHUB_OUTPUT VALIDATE_ARTIFACT=dist/out VALIDATE_ARTIFACT_NAME=proofs EXTRA_CHECKS='[{"task":"a","artifact":"x"}]' bash "$extra"
expect validate-artifact-no-name red "content: refused: validate-artifact and validate-artifact-name are set together or not at all" -- env VALIDATE_ARTIFACT=out bash "$extra"
expect validate-artifact-no-folder red "content: refused: validate-artifact and validate-artifact-name are set together or not at all" -- env VALIDATE_ARTIFACT_NAME=p bash "$extra"
for bad in /a ../a a/.git . 'a b'; do
  expect "validate-artifact-path ($bad)" red "content: refused: validate-artifact is not a folder" -- env VALIDATE_ARTIFACT="$bad" VALIDATE_ARTIFACT_NAME=p bash "$extra"
done
for bad in -a a/b 'a b' .; do
  expect "validate-artifact-name ($bad)" red "content: refused: validate-artifact-name is not a plain artifact name" -- env VALIDATE_ARTIFACT=out VALIDATE_ARTIFACT_NAME="$bad" bash "$extra"
done
expect validate-artifact-one-name red "content: refused: validate-artifact-name and an extra-check's artifact would have one name, extra-a-ubuntu-latest" -- \
  env VALIDATE_ARTIFACT=out VALIDATE_ARTIFACT_NAME=extra-a-ubuntu-latest EXTRA_CHECKS='[{"task":"a","artifact":"x"}]' bash "$extra"

# A jq that fails is a refusal. The functions are called by themselves, so go-lib's reader, which runs jq
# first in extra.sh, stops nothing here. The jq that fails is the call numbered $1, every other one the real
# jq's, so that each of artifact_refusal's reads is reached.
# jq_fails_case <case> <failing call> <function> <arguments...>
jq_fails_case() {
  local name=$1 at=$2
  shift 2
  new_repo
  # shellcheck disable=SC2016 # the inner shell's own
  expect "jq-fails-$name" red "the artifact settings could not be read" -- bash -c '
    . "$1/content/artifact.sh"
    at=$2
    shift 2
    jq() {
      echo >>calls
      [ "$(grep -c "" calls)" != "$at" ] || return 5
      command jq "$@"
    }
    "$@"' _ "$here" "$at" "$@"
}
jq_fails_case input 1 input_refusal 'a*' x
jq_fails_case validate-artifact 1 validate_artifact_refusal .. 'a*'
for read in 1 2 3 4; do
  jq_fails_case "fields-$read" "$read" artifact_refusal '[{"task":"a","artifact":"x"}]' v
done

# artifact-fetched.sh: what was downloaded, read before the script that takes it.
# fetched_case <case> <want: 0 or red> <line> <sha256, or - for that of "hello"> <script that fills the folder got>
hello=$(printf 'hello\n' | sha256sum 2>/dev/null || printf 'hello\n' | shasum -a 256)
hello=${hello%% *}
fetched_case() {
  local s=$4
  [ "$s" != - ] || s=$hello
  new_repo
  (cd "$r" && bash -c "$5")
  expect "fetched-$1" "$2" "$3" -- env -u GITHUB_OUTPUT JOB=j FETCHED=got SHA256="$s" bash "$here/content/artifact-fetched.sh"
}
fetched_case file 0 "6 bytes, sha256 $hello" - 'mkdir got; echo hello >got/a'
fetched_case hidden 0 "6 bytes, sha256 $hello" - 'mkdir got; echo hello >got/.a'
fetched_case no-artifact red "is not there" - ':'
fetched_case empty red "holds 0 entries" - 'mkdir got'
fetched_case two-files red "holds 2 entries" - 'mkdir got; echo hello >got/a; echo hello >got/b'
fetched_case file-and-hidden red "holds 2 entries" - 'mkdir got; echo hello >got/a; echo x >got/.b'
fetched_case link red "which is a link" - 'mkdir got; echo hello >a; ln -s ../a got/a'
fetched_case folder red "which is not a plain file" - 'mkdir -p got/d; echo hello >got/d/a'
fetched_case control-name red "a name with a control character" - 'mkdir got; echo hello >"got/$(printf "a\\nb")"'
fetched_case folder-is-link red "is not there" - 'mkdir real; echo hello >real/a; ln -s real got'
fetched_case other-sha red "with sha256 $hello, not $sum" "$sum" 'mkdir got; echo hello >got/a'
# With no argument an empty or missing SHA256 is red, and never the second way.
fetched_case empty-sha red "SHA256 is not 64 lowercase hex digits" '' 'mkdir got; echo hello >got/a'
new_repo
mkdir "$r/got"; echo hello >"$r/got/a"
expect fetched-missing-sha red "SHA256 is not 64 lowercase hex digits" -- env -u SHA256 -u GITHUB_OUTPUT JOB=j FETCHED=got bash "$here/content/artifact-fetched.sh"
# --print-sha256: the same checks with no digest to hold to, and the one found is given.
printed() { env -u SHA256 JOB=j FETCHED=got GITHUB_OUTPUT="$r/out" bash "$here/content/artifact-fetched.sh" --print-sha256; }
expect fetched-print 0 "6 bytes, sha256 $hello" -- printed
if grep -qxF "sha256=$hello" "$r/out" && grep -q '^file=' "$r/out"; then pass content/fetched-print-output; else fail content/fetched-print-output "the outputs are $(cat "$r/out")"; fi
new_repo
mkdir "$r/got"; echo hello >"$r/got/a"; echo x >"$r/got/b"
expect fetched-print-two-files red "holds 2 entries" -- printed
new_repo
mkdir "$r/got"; ln -s ../a "$r/got/a"
expect fetched-print-link red "which is a link" -- printed
new_repo
mkdir -p "$r/got/d"
expect fetched-print-folder red "which is not a plain file" -- printed
new_repo
mkdir "$r/got"; dd if=/dev/null of="$r/got/a" bs=1 seek=104857601 2>/dev/null
expect fetched-print-over-limit red "over the limit of 104857600" -- printed
new_repo
mkdir "$r/got"; echo hello >"$r/got/a"
expect fetched-print-with-sha red "and SHA256 is set" -- env -u GITHUB_OUTPUT JOB=j FETCHED=got SHA256="$hello" bash "$here/content/artifact-fetched.sh" --print-sha256
expect fetched-other-argument red "not by: --any" -- env -u GITHUB_OUTPUT JOB=j FETCHED=got SHA256="$hello" bash "$here/content/artifact-fetched.sh" --any
# A file of zeros at the limit is taken as far as its sha256, and one byte more is refused for its size.
fetched_case at-limit red "with sha256 " "$sum" 'mkdir got; dd if=/dev/null of=got/a bs=1 seek=104857600 2>/dev/null'
fetched_case over-limit red "of 104857601 bytes, over the limit of 104857600" "$sum" 'mkdir got; dd if=/dev/null of=got/a bs=1 seek=104857601 2>/dev/null'
# The checked file is moved into a new folder of its own below RUNNER_TEMP, and its path is the output.
new_repo
mkdir "$r/got"; echo hello >"$r/got/a"
expect fetched-moved 0 "" -- env JOB=j FETCHED=got SHA256="$hello" GITHUB_OUTPUT="$r/out" bash "$here/content/artifact-fetched.sh"
moved=$(sed -n 's/^file=//p' "$r/out")
case $moved in
  "$scratch"/artifact.*/a)
    if [ -f "$moved" ] && [ ! -e "$r/got/a" ]; then
      pass content/fetched-moved-path
    else
      fail content/fetched-moved-path "the file is not moved"
    fi
    ;;
  *) fail content/fetched-moved-path "the output is $moved" ;;
esac

# extra-check.sh hands the script CI_INPUT_FILE when it is set, and not at all when it is empty.
new_repo
printf '#!/usr/bin/env bash\necho "input ${CI_INPUT_FILE-unset}"\n' >"$r/s.sh"
chmod +x "$r/s.sh"
expect input-file-given 0 "input /tmp/f" -- env RUN_FILE=s.sh TASK=s.sh CI_INPUT_FILE=/tmp/f bash "$here/go-lib/extra-check.sh"
expect input-file-unset 0 "input unset" -- env RUN_FILE=s.sh TASK=s.sh CI_INPUT_FILE= bash "$here/go-lib/extra-check.sh"

# toolchain.sh: each file is a regular file git tracks, and holds a version.
# shellcheck disable=SC2016 # the inner shells' own $1 and $2
tcs="$here/content/toolchain.sh"
new_repo
mkdir "$r/m"
printf 'module x\n\ngo 1.27.5\n' >"$r/m/go.mod"
printf '24.23.0\n' >"$r/.node-version"
printf 'module x\n' >"$r/m/nogo.mod"
printf 'lts\n' >"$r/.nvmrc"
ln -s m/go.mod "$r/link.mod"
git -C "$r" add m .node-version m/nogo.mod .nvmrc link.mod 2>/dev/null
git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q -m files
printf 'module x\n\ngo 1.27.5\n' >"$r/untracked.mod"
expect toolchain-none 0 "" -- bash -c 'cd "$1" && env GO_FILE= NODE_FILE= bash "$2"' _ "$r" "$tcs"
expect toolchain-go 0 "content: Go from m/go.mod, the toolchain local" -- bash -c 'cd "$1" && env -u GITHUB_ENV GO_FILE=m/go.mod bash "$2"' _ "$r" "$tcs"
expect toolchain-go-env 0 "GOTOOLCHAIN=local" -- bash -c 'cd "$1" && : >"$3" && env GITHUB_ENV="$3" GO_FILE=m/go.mod bash "$2" >/dev/null && cat "$3"' _ "$r" "$tcs" "$scratch/gh-env"
expect toolchain-node 0 "content: Node from .node-version" -- bash -c 'cd "$1" && env NODE_FILE=.node-version bash "$2"' _ "$r" "$tcs"
expect toolchain-untracked red "untracked.mod, is not a regular file git tracks" -- bash -c 'cd "$1" && env GO_FILE=untracked.mod bash "$2"' _ "$r" "$tcs"
expect toolchain-link red "link.mod, is not a regular file git tracks" -- bash -c 'cd "$1" && env GO_FILE=link.mod bash "$2"' _ "$r" "$tcs"
expect toolchain-folder red "m, is not a regular file git tracks" -- bash -c 'cd "$1" && env GO_FILE=m bash "$2"' _ "$r" "$tcs"
expect toolchain-no-go-line red "has no go line naming a version" -- bash -c 'cd "$1" && env GO_FILE=m/nogo.mod bash "$2"' _ "$r" "$tcs"
expect toolchain-no-node-version red "holds no version on its first line" -- bash -c 'cd "$1" && env NODE_FILE=.nvmrc bash "$2"' _ "$r" "$tcs"

# toolchain.sh, run and tools-file: an executable tracked script; a tools-file whose go and node keys give versions, and red without one.
new_repo
printf '#!/bin/sh\necho hi\n' >"$r/ok.sh"; chmod +x "$r/ok.sh"
printf 'x\n' >"$r/plain.sh"
printf 'go: 1.27.4\nnode: "24.23.0" # lts\nother: 1\n' >"$r/tools.yaml"
printf 'go: 1.27.4\n' >"$r/nonode.yaml"
printf 'go: latest\nnode: 24.23.0\n' >"$r/badgo.yaml"
git -C "$r" add ok.sh plain.sh tools.yaml nonode.yaml badgo.yaml
git -C "$r" -c user.name=t -c user.email=t@example.invalid commit -q -m scripts
expect run-ok 0 "content: run ok.sh" -- bash -c 'cd "$1" && env RUN_FILE=ok.sh bash "$2"' _ "$r" "$tcs"
expect run-not-executable red "plain.sh, is not an executable file" -- bash -c 'cd "$1" && env RUN_FILE=plain.sh bash "$2"' _ "$r" "$tcs"
expect run-untracked red "nowhere.sh, is not a regular file git tracks" -- bash -c 'cd "$1" && env RUN_FILE=nowhere.sh bash "$2"' _ "$r" "$tcs"
expect tools-file-versions 0 "content: node 24.23.0 from tools.yaml" -- bash -c 'cd "$1" && env -u GITHUB_ENV -u GITHUB_OUTPUT TOOLS_FILE=tools.yaml bash "$2"' _ "$r" "$tcs"
expect tools-file-outputs 0 "go=1.27.4" -- bash -c 'cd "$1" && : >"$3" && env -u GITHUB_ENV GITHUB_OUTPUT="$3" TOOLS_FILE=tools.yaml bash "$2" >/dev/null && cat "$3"' _ "$r" "$tcs" "$scratch/gh-output"
expect tools-file-outputs-node 0 "node=24.23.0" -- cat "$scratch/gh-output"
expect tools-file-no-key red "has no top-level node key holding a version" -- bash -c 'cd "$1" && env TOOLS_FILE=nonode.yaml bash "$2"' _ "$r" "$tcs"
expect tools-file-no-version red "has no top-level go key holding a version" -- bash -c 'cd "$1" && env TOOLS_FILE=badgo.yaml bash "$2"' _ "$r" "$tcs"

# task.sh: the task runner comes from the repository's tools.lock, a release binary checked against its
# sha256, with no Go. A curl that serves a local archive stands in for the download.
task="$here/content/task.sh"
mkdir -p "$scratch/stub" "$scratch/arc"
printf '#!/bin/sh\necho task\n' >"$scratch/arc/task"
chmod +x "$scratch/arc/task"
tar -czf "$scratch/task.tar.gz" -C "$scratch/arc" task
# shellcheck disable=SC2016 # the stub's own $@ and $out
printf '#!/bin/sh\nwhile [ "$#" -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done\ncp "%s" "$out"\n' "$scratch/task.tar.gz" >"$scratch/stub/curl"
chmod +x "$scratch/stub/curl"
sum=$(if command -v sha256sum >/dev/null; then sha256sum "$scratch/task.tar.gz"; else shasum -a 256 "$scratch/task.tar.gz"; fi | cut -d' ' -f1)
wrongsum=${sum/#?/$([ "${sum:0:1}" = 0 ] && echo 1 || echo 0)}
new_repo
printf 'task linux amd64 %s https://example.invalid/task.tar.gz\n' "$sum" >"$r/tools.lock"
rm -rf "${scratch:?}/bin"
expect task-pinned 0 "task for linux/amd64: sha256 $sum" -- env PATH="$scratch/stub:$PATH" LOCK=tools.lock BIN="$scratch/bin" bash "$task"
[ -x "$scratch/bin/task" ] || fail content/task-pinned "no task binary in the bin folder"
printf 'task linux amd64 %s https://example.invalid/task.tar.gz\n' "$wrongsum" >"$r/tools.lock"
rm -rf "${scratch:?}/bin"
expect task-wrong-sha256 red "is sha256 $sum, and the lock says $wrongsum" -- env PATH="$scratch/stub:$PATH" LOCK=tools.lock BIN="$scratch/bin" bash "$task"
[ ! -e "$scratch/bin/task" ] || fail content/task-wrong-sha256 "the archive was unpacked after its sha256 was refused"
printf 'golangci-lint linux amd64 %s https://example.invalid/x.tar.gz\n' "$sum" >"$r/tools.lock"
expect task-no-line red "has no task line" -- env LOCK=tools.lock BIN="$scratch/bin" bash "$task"
printf 'task build github.com/go-task/task/v3/cmd/task@v3.55.0\n' >"$r/tools.lock"
expect task-built red "builds task from source, which needs Go" -- env LOCK=tools.lock BIN="$scratch/bin" bash "$task"
printf 'task darwin arm64 %s https://example.invalid/task.tar.gz\n' "$sum" >"$r/tools.lock"
expect task-no-linux red "has no task line for linux amd64" -- env LOCK=tools.lock BIN="$scratch/bin" bash "$task"
rm "$r/tools.lock"
expect task-no-lock red "no tools.lock" -- env LOCK=tools.lock BIN="$scratch/bin" bash "$task"

# ---------------------------------------------------------------------------------------------------
# tools.sh: a download that is not its pin is refused. Each case runs a copy of tools.sh with one
# character of one pin changed, so the real download meets a pin it cannot match: lychee's archive
# by its sha256, and hatch's module by its go.sum hash, after the pinned Go is fetched. Both fetch
# over the network.

# pinned <name>: the value tools.sh gives the pin.
pinned() { awk -v k="$1" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' content/tools.sh; }
# wrong_pin <name> <position> <file>: tools.sh with the pin's character at <position> (from 1)
# changed, written to <file>; the changed pin is printed.
wrong_pin() {
  local v ch new
  v=$(pinned "$1")
  ch=${v:$(($2 - 1)):1}
  if [ "$ch" = 0 ]; then new=${v:0:$(($2 - 1))}1${v:$2}; else new=${v:0:$(($2 - 1))}0${v:$2}; fi
  awk -v k="$1" -v n="$new" 'index($0, k "=") == 1 { print k "=" n; next } { print }' content/tools.sh >"$3"
  cmp -s content/tools.sh "$3" && { echo "wrong_pin: $1 changed nothing" >&2; return 1; }
  printf '%s\n' "$new"
}

new_repo
lychee_pin=$(pinned LYCHEE_SHA256)
wrong=$(wrong_pin LYCHEE_SHA256 1 "$scratch/tools-lychee.sh")
expect tools-wrong-sha256 red "lychee.tar.gz is sha256 $lychee_pin, not the pinned $wrong" -- bash "$scratch/tools-lychee.sh" "$scratch/tools-lychee" lychee
[ ! -e "$scratch/tools-lychee/bin/lychee" ] || fail content/tools-wrong-sha256 "the archive was unpacked after its sha256 was refused"

hatch_pin=$(pinned HATCH_SUM)
wrong=$(wrong_pin HATCH_SUM 4 "$scratch/tools-hatch.sh")
expect tools-wrong-hatch-sum red "hatch $(pinned HATCH_VERSION) downloads as $hatch_pin, not the pinned $wrong" -- bash "$scratch/tools-hatch.sh" "$scratch/tools-hatch" hatch
[ ! -e "$scratch/tools-hatch/bin/hatch" ] || fail content/tools-wrong-hatch-sum "hatch was built after its sum was refused"

# gitleaks is pinned twice: in tools.sh, and as a module in tools/gitleaks.mod and .sum, which hatch leak
# builds at a push. gitleaks_pins <mod> <sum>: red unless both name tools.sh's version and no other, and
# the mod has no replace, which would build another module under that version.
gitleaks_pins() {
  awk -v want="$gv" -v mod="$1" -v sum="$2" '
    function red(s) { print "gitleaks pins: " s; bad = 1 }
    FILENAME == mod && ($1 == "replace" || / => /) { red(mod " has a replace") }
    { at = 0; for (i = 1; i < NF; i++) if ($i == "github.com/zricethezav/gitleaks/v8") at = i + 1 }
    !at { next }
    { v = $at; sub(/\/go\.mod$/, "", v); n[FILENAME]++ }
    v != want { red(FILENAME " has gitleaks " v ", content/tools.sh " want) }
    END {
      if (n[mod] != 1) red(mod " names a version of gitleaks " n[mod] + 0 " times, not once")
      if (n[sum] != 2) red(sum " has " n[sum] + 0 " lines of gitleaks, not two")
      exit bad
    }' "$1" "$2"
}
new_repo
gv="v$(pinned GITLEAKS_VERSION)"
gm="$here/tools/gitleaks.mod"
gs="$here/tools/gitleaks.sum"
expect tools-gitleaks-pins 0 "" -- gitleaks_pins "$gm" "$gs"
awk -v v="$gv" '/gitleaks\/v8 v/ { sub(v, "v8.0.0") } { print }' "$gm" >"$scratch/other.mod"
expect tools-gitleaks-pins-mod red "other.mod has gitleaks v8.0.0, content/tools.sh $gv" -- gitleaks_pins "$scratch/other.mod" "$gs"
awk -v v="$gv" '/gitleaks\/v8 v/ { sub(v, "v8.0.0") } { print }' "$gs" >"$scratch/other.sum"
expect tools-gitleaks-pins-sum red "other.sum has gitleaks v8.0.0, content/tools.sh $gv" -- gitleaks_pins "$gm" "$scratch/other.sum"
awk '!/gitleaks\/v8 v/' "$gs" >"$scratch/none.sum"
expect tools-gitleaks-pins-none red "none.sum has 0 lines of gitleaks, not two" -- gitleaks_pins "$gm" "$scratch/none.sum"
{ cat "$gm"; echo 'replace github.com/zricethezav/gitleaks/v8 => ./mine'; } >"$scratch/replace.mod"
expect tools-gitleaks-pins-replace red "replace.mod has a replace" -- gitleaks_pins "$scratch/replace.mod" "$gs"


# ---------------------------------------------------------------------------------------------------
# js: the setting's legs. plan.sh's js-check and matrix (on, off, and the selection skipping a leg),
# js.sh's refusals and whole-tree lines, and js-leg.sh run against stubs of npm, npx and node.

js_case() { # <case> <want: js-check js, two fields> <NAME=value...>
  local name=$1 want=$2 got
  shift 2
  got=$(cd "$r" && env -u GITHUB_OUTPUT SKIP=false LINKS=true SECRETS=true VALIDATE=v "$@" bash "$plan" 2>&1 | awk -F= '/^(js-check|js)=/ { printf "%s%s", sep, $2; sep = " " }') || true
  if [ "$got" = "$want" ]; then pass "content/$name"; else fail "content/$name" "want '$want', got '$got'"; fi
}
jsset='{"node-version-file":".node-version","dir":"app","vitest":true,"storybook":{"paths":["app/src/shared/**"]},"node-test":["lambda"],"timeout":12}'
vit='{"leg":"vitest","name":"vitest","dir":"app","command":"","minutes":12,"playwright":false}'
sto='{"leg":"storybook","name":"storybook","dir":"app","command":"npm run build-storybook","minutes":12,"playwright":false}'
nod='{"leg":"node-test","name":"node-test lambda","dir":"lambda","command":"","minutes":12,"playwright":false}'
new_repo
js_case plan-js-off 'false []' CHECKS='{}'
js_case plan-js-empty-object 'false []' JS='{}' CHECKS='{}'
js_case plan-js-full "true [$vit,$sto,$nod]" JS="$jsset" CHECKS='{}'
js_case plan-js-checks-on "true [$vit,$sto,$nod]" JS="$jsset" CHECKS='{"extra-check:js:vitest":true,"extra-check:js:storybook":true,"extra-check:js:node-test:lambda":true}'
js_case plan-js-storybook-skipped "true [$vit,$nod]" JS="$jsset" CHECKS='{"extra-check:js:vitest":true,"extra-check:js:storybook":false,"extra-check:js:node-test:lambda":true}'
js_case plan-js-vitest-skipped "true [$sto]" JS="$jsset" CHECKS='{"extra-check:js:vitest":false,"extra-check:js:storybook":true,"extra-check:js:node-test:lambda":false}'
js_case plan-js-node-test-skipped "true [$vit]" JS="$jsset" CHECKS='{"extra-check:js:vitest":true,"extra-check:js:storybook":false,"extra-check:js:node-test:lambda":false}'
js_case plan-js-all-skipped 'false []' JS="$jsset" CHECKS='{"extra-check:js:vitest":false,"extra-check:js:storybook":false,"extra-check:js:node-test:lambda":false}'
js_case plan-js-non-code-skip 'false []' JS="$jsset" SKIP=true CHECKS='{"extra-check:js:vitest":true,"extra-check:js:storybook":true,"extra-check:js:node-test:lambda":true}'
js_case plan-js-vitest-only 'true [{"leg":"vitest","name":"vitest","dir":".","command":"","minutes":15,"playwright":false}]' JS='{"node-version-file":".nv","vitest":true}' CHECKS='{}'

# js.sh: the whole-tree lines the changes action reads, and each refusal.
jsx="$here/content/js.sh"
expect js-sh-off 0 "" -- env -u GITHUB_OUTPUT JS= bash "$jsx"
expect js-sh-lines 0 "extra-check:js:vitest app/**" -- env -u GITHUB_OUTPUT JS="$jsset" bash "$jsx"
expect js-sh-lines-storybook 0 "extra-check:js:storybook app/src/shared/**" -- env -u GITHUB_OUTPUT JS="$jsset" bash "$jsx"
expect js-sh-lines-node-test 0 "extra-check:js:node-test:lambda lambda/**" -- env -u GITHUB_OUTPUT JS="$jsset" bash "$jsx"
expect js-sh-root-dir 0 "extra-check:js:vitest **" -- env -u GITHUB_OUTPUT JS='{"node-version-file":".nv","vitest":true}' bash "$jsx"
expect js-sh-not-an-object red "content: refused: js is not a JSON object" -- env JS='[1]' bash "$jsx"
expect js-sh-bad-json red "content: refused: js is not a JSON object" -- env JS='vitest' bash "$jsx"
expect js-sh-unknown-key red "content: refused: js holds a key it does not take" -- env JS='{"node-version-file":".nv","vitest":true,"jest":true}' bash "$jsx"
expect js-sh-no-leg red "content: refused: js names no leg" -- env JS='{"node-version-file":".nv"}' bash "$jsx"
expect js-sh-no-node-file red "content: refused: js needs node-version-file" -- env JS='{"vitest":true}' bash "$jsx"
expect js-sh-vitest-type red "content: refused: js holds a value of the wrong type" -- env JS='{"node-version-file":".nv","vitest":"yes"}' bash "$jsx"
expect js-sh-storybook-no-paths red "content: refused: js storybook needs paths" -- env JS='{"node-version-file":".nv","storybook":{"command":"npm run sb"}}' bash "$jsx"
expect js-sh-storybook-empty-paths red "content: refused: js storybook needs paths" -- env JS='{"node-version-file":".nv","storybook":{"paths":[]}}' bash "$jsx"
expect js-sh-node-test-twice red "content: refused: js node-test names a directory twice" -- env JS='{"node-version-file":".nv","node-test":["a","a"]}' bash "$jsx"
expect js-sh-node-test-root red "content: refused: js node-test holds ." -- env JS='{"node-version-file":".nv","node-test":["."]}' bash "$jsx"
expect js-sh-timeout red "content: refused: js timeout is not a whole number of minutes from 1 to 30" -- env JS='{"node-version-file":".nv","vitest":true,"timeout":31}' bash "$jsx"
for bad in '/etc/x' '../x' 'a/../x' './x' 'a//x' 'a b' '-x' 'a/'; do
  expect "js-sh-dir-path ($bad)" red "content: refused: js dir, $bad," -- \
    env JS="$(jq -cn --arg p "$bad" '{"node-version-file": ".nv", vitest: true, dir: $p}')" bash "$jsx"
  expect "js-sh-node-file-path ($bad)" red "content: refused: js needs node-version-file" -- \
    env JS="$(jq -cn --arg p "$bad" '{"node-version-file": $p, vitest: true}')" bash "$jsx"
  expect "js-sh-node-test-path ($bad)" red "content: refused: js node-test holds $bad" -- \
    env JS="$(jq -cn --arg p "$bad" '{"node-version-file": ".nv", "node-test": [$p]}')" bash "$jsx"
done

# js-leg.sh: against stubs of npm, npx and node that record what they were called with.
leg="$here/content/js-leg.sh"
new_repo
mkdir -p "$r/app" "$r/lambda" "$r/bare"
echo '{}' >"$r/app/package.json"
echo '{}' >"$r/app/package-lock.json"
echo '{}' >"$r/lambda/package.json"
echo '{}' >"$r/bare/package.json"
commit stubs
stubs="$scratch/js-stubs"
mkdir -p "$stubs"
for t in npm npx node; do
  printf '#!/usr/bin/env bash\necho "%s $PWD $*" >>"$JS_CALLS"\n' "$t" >"$stubs/$t"
  chmod +x "$stubs/$t"
done
# The system packages' script runs as a Linux runner's user would: sudo keeps the stubs' environment.
printf '#!/usr/bin/env bash\nexec "$@"\n' >"$stubs/sudo"
printf '#!/usr/bin/env bash\necho Linux\n' >"$stubs/uname"
printf '#!/usr/bin/env bash\necho 1000\n' >"$stubs/id"
chmod +x "$stubs/sudo" "$stubs/uname" "$stubs/id"
# leg_case <case> <want: a line of the calls, or red> <NAME=value...>
leg_case() {
  local name=$1 want=$2 out status
  shift 2
  : >"$scratch/js-calls"
  set +e
  out=$(cd "$r" && env PATH="$stubs:$PATH" JS_CALLS="$scratch/js-calls" RUNNER_TEMP="$scratch" "$@" bash "$leg" 2>&1)
  status=$?
  set -e
  if [ "$want" = red ]; then
    if [ "$status" != 0 ]; then pass "content/$name"; else fail "content/$name" "exit 0, want red"; fi
  elif [ "$status" = 0 ] && grep -qF -- "$want" "$scratch/js-calls"; then pass "content/$name"
  else fail "content/$name" "exit $status, no call holding '$want' in: $(tr '\n' '|' <"$scratch/js-calls") $out"; fi
}
leg_case leg-vitest-changed "vitest run --passWithNoTests --changed $c" LEG=vitest DIR=app BASE="$c" FULL=false
leg_case leg-vitest-installs "npm $r/app ci --no-audit --no-fund" LEG=vitest DIR=app BASE="$c" FULL=false
leg_case leg-vitest-full "vitest run --passWithNoTests" LEG=vitest DIR=app BASE="$c" FULL=true
leg_case leg-vitest-no-base "vitest run --passWithNoTests" LEG=vitest DIR=app BASE= FULL=false
leg_case leg-storybook "npm $r/app ci --no-audit --no-fund" LEG=storybook DIR=app COMMAND='npm run build-storybook' BASE= FULL=false
leg_case leg-storybook-command "npm $r/app run build-storybook" LEG=storybook DIR=app COMMAND='npm run build-storybook' BASE= FULL=false
leg_case leg-storybook-no-command red LEG=storybook DIR=app COMMAND= BASE= FULL=false
leg_case leg-node-test "node $r/lambda --test" LEG=node-test DIR=lambda BASE= FULL=false
leg_case leg-node-test-lockfile "npm $r/app ci --no-audit --no-fund" LEG=node-test DIR=app BASE= FULL=false
leg_case leg-vitest-no-lockfile red LEG=vitest DIR=bare BASE= FULL=false

# The ruled additions: vitest whole, Storybook with the Playwright shell, and the static legs.
leg_case leg-vitest-whole "vitest run --passWithNoTests" LEG=vitest DIR=app COMMAND=whole BASE="$c" FULL=false
if grep -qF -- "--changed" "$scratch/js-calls"; then fail content/leg-vitest-whole-not-changed "a whole run passed --changed"; else pass content/leg-vitest-whole-not-changed; fi
leg_case leg-storybook-playwright "playwright install --only-shell chromium" LEG=storybook DIR=app COMMAND='npx vitest run' PLAYWRIGHT=true BASE= FULL=false
if grep -qF -- "npx $r/app --no-install playwright install-deps chromium" "$scratch/js-calls"; then pass content/leg-storybook-playwright-deps; else fail content/leg-storybook-playwright-deps "no install-deps call"; fi
leg_case leg-storybook-no-playwright "npm $r/app ci --no-audit --no-fund" LEG=storybook DIR=app COMMAND='npx vitest run' PLAYWRIGHT=false BASE= FULL=false
if grep -qF -- "playwright" "$scratch/js-calls"; then fail content/leg-storybook-no-playwright-none "playwright ran without the setting"; else pass content/leg-storybook-no-playwright-none; fi
leg_case leg-static "npm $r/app ci --no-audit --no-fund" LEG=static DIR=app COMMAND='npx biome ci' BASE= FULL=false
leg_case leg-static-command "biome ci" LEG=static DIR=app COMMAND='npx biome ci' BASE= FULL=false
leg_case leg-static-no-command red LEG=static DIR=app COMMAND= BASE= FULL=false
sset='{"node-version-file":".nv","dir":"app","vitest":"whole","storybook":{"paths":["app/**/*.stories.*"],"playwright":true,"command":"npx vitest run"},"static":{"biome":"npx biome ci","tsc":"npx tsc --noEmit"}}'
js_case plan-js-whole-playwright-static 'true [{"leg":"vitest","name":"vitest","dir":"app","command":"whole","minutes":15,"playwright":false},{"leg":"storybook","name":"storybook","dir":"app","command":"npx vitest run","minutes":15,"playwright":true},{"leg":"static","name":"static biome","dir":"app","command":"npx biome ci","minutes":15,"playwright":false},{"leg":"static","name":"static tsc","dir":"app","command":"npx tsc --noEmit","minutes":15,"playwright":false}]' JS="$sset" CHECKS='{}'
js_case plan-js-static-skipped 'true [{"leg":"static","name":"static tsc","dir":"app","command":"npx tsc --noEmit","minutes":15,"playwright":false}]' JS="$sset" CHECKS='{"extra-check:js:vitest":false,"extra-check:js:storybook":false,"extra-check:js:static:biome":false,"extra-check:js:static:tsc":true}'
js_case plan-js-static-off 'false []' JS="$sset" SKIP=true CHECKS='{}'
expect js-sh-lines-static 0 "extra-check:js:static:biome app/**" -- env -u GITHUB_OUTPUT JS="$sset" bash "$jsx"
expect js-sh-vitest-whole-ok 0 "extra-check:js:vitest app/**" -- env -u GITHUB_OUTPUT JS="$sset" bash "$jsx"
expect js-sh-vitest-bad red "content: refused: js holds a value of the wrong type" -- env JS='{"node-version-file":".nv","vitest":"related"}' bash "$jsx"
expect js-sh-static-bad-name red "content: refused: js holds a value of the wrong type" -- env JS='{"node-version-file":".nv","static":{"Bi ome":"x"}}' bash "$jsx"
expect js-sh-static-empty red "content: refused: js holds a value of the wrong type" -- env JS='{"node-version-file":".nv","static":{"biome":" "}}' bash "$jsx"
expect js-sh-static-only 0 "extra-check:js:static:knip **" -- env -u GITHUB_OUTPUT JS='{"node-version-file":".nv","static":{"knip":"npx knip"}}' bash "$jsx"
expect js-sh-playwright-type red "content: refused: js holds a value of the wrong type" -- env JS='{"node-version-file":".nv","storybook":{"paths":["a"],"playwright":"yes"}}' bash "$jsx"
leg_case leg-no-dir red LEG=vitest DIR=nowhere BASE= FULL=false
leg_case leg-unknown red LEG=jest DIR=app BASE= FULL=false


# runner and max-jobs (content/runner.sh): one runs-on label; a whole number of legs at once, 0 to 256.
rsh="$here/content/runner.sh"
expect runner-default 0 "content: runner ubuntu-latest, max-jobs 0" -- bash "$rsh"
expect runner-label 0 "content: runner linux-8core-arm64, max-jobs 1" -- env RUNNER=linux-8core-arm64 MAX_JOBS=1 bash "$rsh"
expect runner-list red "content: refused: runner is 'ubuntu-latest, macos-latest', which is not a runs-on label" -- env RUNNER='ubuntu-latest, macos-latest' bash "$rsh"
expect runner-expression red "which is not a runs-on label" -- env RUNNER='${{ github.token }}' bash "$rsh"
expect max-jobs-over red "content: refused: max-jobs is '257', which is not a whole number from 0 to 256" -- env MAX_JOBS=257 bash "$rsh"
expect max-jobs-word red "content: refused: max-jobs is 'x'" -- env MAX_JOBS=x bash "$rsh"
# content.yml runs every job on the runner input, extra-check's ubuntu-latest legs too, and caps both matrices.
if [ "$(grep -c '^    runs-on: ubuntu-latest' "$here/.github/workflows/content.yml")" = 0 ] && grep -qF "runs-on: \${{ matrix.runner == 'ubuntu-latest' && inputs.runner || matrix.runner }}" "$here/.github/workflows/content.yml"; then pass content/wf-runner; else fail content/wf-runner "a job is fixed on ubuntu-latest"; fi
if [ "$(grep -c 'max-parallel: ${{ inputs.max-jobs > 0 && inputs.max-jobs || 256 }}' "$here/.github/workflows/content.yml")" = 2 ]; then pass content/wf-max-jobs; else fail content/wf-max-jobs "a matrix has no max-parallel from max-jobs"; fi

# content.yml wires the legs: the gate waits on the js job and may skip it, and the npm cache is saved on a push to the default branch alone.
wf="$here/.github/workflows/content.yml"
if grep -q 'needs: \[changes, validate, links, secrets, extra-check, js\]' "$wf"; then pass content/wf-gate-needs-js; else fail content/wf-gate-needs-js "gate does not need js"; fi
if grep -qF 'may-skip: '"'"'["validate", "links", "secrets", "extra-check", "js"]'"'" "$wf"; then pass content/wf-gate-may-skip-js; else fail content/wf-gate-may-skip-js "gate may not skip js"; fi
if grep -qF "github.event_name == 'push' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch)" "$wf"; then pass content/wf-cache-save-main; else fail content/wf-cache-save-main "no cache save on the default branch alone"; fi
if [ "$(grep -c 'actions/cache/save@' "$wf")" = 2 ] && [ "$(grep -c "^        if: .*github.event_name == 'push' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch)" "$wf")" = 2 ]; then pass content/wf-cache-save-twice-on-main; else fail content/wf-cache-save-twice-on-main "the npm and Playwright saves are not each on the default branch alone"; fi
if grep -qF 'retention-days: 3' "$wf" && grep -qF 'if: failure()' "$wf"; then pass content/wf-log-kept-3-days; else fail content/wf-log-kept-3-days "the failed leg's log is not kept three days"; fi
if grep -qF "pull_request | push | workflow_dispatch) ;;" "$wf"; then pass content/wf-dispatch-accepted; else fail content/wf-dispatch-accepted "workflow_dispatch is refused"; fi

# The steps that hand out and take an artifact, each as it should be in its job. A fetch and an upload run only
# with their names set, so a call without the fields uploads and downloads nothing.
# job_steps <workflow> <job> <first step's name> <last step's name>: those steps' lines, comments left out, each
# action's commit written <sha>.
job_steps() {
  awk -v job="  $2:" -v first="      - name: $3" -v last="      - name: $4" '
    /^  [a-z][a-z0-9-]*:$/ { in_job = ($0 == job) }
    !in_job { next }
    $0 == first { on = 1 }
    on && /^      - / && done { exit }
    $0 == last { done = 1 }
    on' "$1" | grep -vE '^ *(#|$)' | sed -E 's/@[0-9a-f]{40} # v.*/@<sha>/'
}
wired() { # <case> <want> <workflow> <job> <first> <last>
  local got
  got=$(job_steps "$3" "$4" "$5" "$6")
  if [ "$got" = "$2" ]; then pass "content/$1"; else fail "content/$1" "the steps are not as they should be: $got"; fi
}
upload_steps() { # <if> <job's name> <folder> <artifact's name>
  printf '%s\n' "      - name: the artifact folder
        if: $1
        env:
          JOB: $2
          ARTIFACT: $3
        run: bash \"\$RUNNER_TEMP/birdtable-ci/content/artifact-check.sh\"
      - name: upload the artifact
        if: $1
        uses: actions/upload-artifact@<sha>
        with:
          name: $4
          path: $3
          retention-days: 7
          overwrite: true
          if-no-files-found: error
          include-hidden-files: true"
}
fetch_steps() { # <the name's expression> <the sha256's> <job's name>
  printf '%s\n' "      - name: a folder for the artifact to fetch
        id: fetch-folder
        if: $1 != ''
        run: |
          folder=\$(mktemp -d \"\$RUNNER_TEMP/fetched.XXXXXX\")
          echo \"folder=\$folder\" >>\"\$GITHUB_OUTPUT\"
      - name: fetch the artifact
        if: $1 != ''
        uses: actions/download-artifact@<sha>
        with:
          name: \${{ $1 }}
          path: \${{ steps.fetch-folder.outputs.folder }}
      - name: the fetched artifact
        id: input
        if: $1 != ''
        env:
          JOB: $3
          FETCHED: \${{ steps.fetch-folder.outputs.folder }}
          SHA256: \${{ $2 }}
        run: bash \"\$RUNNER_TEMP/birdtable-ci/content/artifact-fetched.sh\""
}
wired wf-artifact "$(upload_steps "matrix.artifact != ''" 'extra-check ${{ matrix.task }} ${{ matrix.runner }}' '${{ matrix.artifact }}' '${{ matrix.artifact-name }}')" \
  "$wf" extra-check 'the artifact folder' 'upload the artifact'
wired wf-validate-artifact "$(upload_steps "inputs.validate-artifact != '' && inputs.validate-artifact-name != ''" validate '${{ inputs.validate-artifact }}' '${{ inputs.validate-artifact-name }}')" \
  "$wf" validate 'the artifact folder' 'upload the artifact'
wired wf-input "$(fetch_steps matrix.input-artifact matrix.input-sha256 'extra-check ${{ matrix.task }} ${{ matrix.runner }}')" \
  "$wf" extra-check 'a folder for the artifact to fetch' 'the fetched artifact'
wired wf-tag-push-input "$(fetch_steps inputs.input-artifact inputs.input-sha256 make)" \
  "$here/.github/workflows/tag-push.yml" make 'a folder for the artifact to fetch' 'the fetched artifact'
# Right before the script: after prepare and before the check, and before the caller's tasks, with no step between.
order() { # <case> <workflow> <job> <the names, in order, joined by |>
  local got
  got=$(awk -v job="  $3:" '/^  [a-z][a-z0-9-]*:$/ { in_job = ($0 == job) } in_job && /^      - name: / { sub(/^      - name: /, ""); print }' "$2" | paste -sd '|' -)
  case "$got|" in *"|$4|"*) pass "content/$1" ;; *) fail "content/$1" "the steps are $got" ;; esac
}
order wf-input-order "$wf" extra-check 'prepare|a folder for the artifact to fetch|fetch the artifact|the fetched artifact|the check'
order wf-tag-push-order "$here/.github/workflows/tag-push.yml" make "a folder for the artifact to fetch|fetch the artifact|the fetched artifact|the caller's tasks"
if grep -qF 'CI_INPUT_FILE: ${{ steps.input.outputs.file }}' <<<"$(job_steps "$wf" extra-check 'the check' 'the check')"; then pass content/wf-input-file; else fail content/wf-input-file "the check is not given the fetched file"; fi
for v in 'VALIDATE_ARTIFACT: ${{ inputs.validate-artifact }}' 'VALIDATE_ARTIFACT_NAME: ${{ inputs.validate-artifact-name }}'; do
  if grep -qF -- "$v" "$wf"; then pass "content/wf-extra-given (${v%%:*})"; else fail "content/wf-extra-given (${v%%:*})" "changes does not pass $v"; fi
done
# validate's checkout of birdtable/ci holds what artifact-check.sh reads, and is moved out of the tree with or without prepare.
co=$(awk '/^  validate:$/ { on = 1 } /^  links:$/ { on = 0 } on' "$wf")
if [ "$(grep -cF "if: inputs.prepare != '' || inputs.validate-artifact != ''" <<<"$co")" = 2 ] && grep -qE '^            go-lib$' <<<"$co"; then pass content/wf-validate-checkout; else fail content/wf-validate-checkout "validate's checkout of birdtable/ci is not there for the artifact"; fi

echo "$fails failed"
[ "$fails" = 0 ]
