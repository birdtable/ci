# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# In a repository that is not public, lint-base.sh fetches the commit a lint config's new-from-rev names, which
# a shallow checkout lacks, with the job's token: in git's extra header alone, never in an argument, and never
# printed. Where it cannot, it is red and says so. With GH_TOKEN empty (a public repository) it fetches
# nothing, and extra-check.sh's own fetch (tests/go-lib/extra-check.sh) is the public path, unchanged.
fresh_clone() { # $1 the origin
  in_work rm -rf .git
  in_work git init -q
  in_work git remote add origin "$1"
}

check() {
  local src=$work.src base real_git
  real_git=$(command -v git)
  rm -rf "$src" "$work"
  mkdir -p "$src"
  (cd "$src" && git init -q && echo a >a && git add a &&
    GIT_AUTHOR_NAME=ci GIT_AUTHOR_EMAIL=ci@example.com GIT_COMMITTER_NAME=ci GIT_COMMITTER_EMAIL=ci@example.com git commit -q -m base) ||
    fail "could not make the origin"
  base=$(git -C "$src" rev-parse HEAD)
  fresh_clone "$src"
  put .golangci.yml "issues:" "  new-from-rev: $base # the commit before the adoption"
  # git, logged on a fetch: its arguments, and the extra header's key and scheme (never the encoded secret).
  stub_cmd git "[ \"\$1\" != fetch ] || echo \"git \$* key=\${GIT_CONFIG_KEY_0:-none} value=\${GIT_CONFIG_VALUE_0%% *}\" >>\"\$GIT_LOG\"; exec $real_git \"\$@\""

  # A public repository: no token, no fetch here.
  : >"$work.log"
  run go-lib/lint-base.sh "JOB=extra-check shards ubuntu-latest" "GIT_LOG=$work.log"
  want_exit 0
  [ ! -s "$work.log" ] || fail "no token: want no fetch, got '$(cat "$work.log")'"
  ! in_work git cat-file -e "$base^{commit}" 2>/dev/null || fail "no token: the commit was fetched"

  # A private repository: the token goes in git's extra header.
  run go-lib/lint-base.sh "JOB=extra-check shards ubuntu-latest" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test SERVER_URL=https://github.com
  want_exit 0
  want_says "the lint's base $base fetched with the job's token"
  in_work git cat-file -e "$base^{commit}" || fail "with a token: the commit was not fetched"
  grep -qxF "git fetch --quiet --depth=1 origin $base key=http.https://github.com/.extraheader value=AUTHORIZATION:" "$work.log" ||
    fail "with a token: want it in git's extra header, got '$(cat "$work.log")'"
  ! grep -q fake-token-for-test "$work.log" || fail "the token reached git's arguments"
  want_not_says fake-token-for-test

  # The commit already there: no fetch.
  : >"$work.log"
  run go-lib/lint-base.sh "JOB=extra-check shards ubuntu-latest" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 0
  [ ! -s "$work.log" ] || fail "the commit present: want no fetch, got '$(cat "$work.log")'"

  # An origin that cannot answer: red, and the token not printed.
  fresh_clone "$work.nowhere"
  run go-lib/lint-base.sh "JOB=extra-check shards ubuntu-latest" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 1
  want_says "the lint config's new-from-rev is $base, which this checkout lacks and cannot fetch from origin with the job's token"
  want_not_says fake-token-for-test

  # No new-from-rev: nothing to fetch.
  rm -f "$work/.golangci.yml"
  : >"$work.log"
  run go-lib/lint-base.sh "JOB=extra-check shards ubuntu-latest" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 0
  [ ! -s "$work.log" ] || fail "no new-from-rev: want no fetch, got '$(cat "$work.log")'"
  rm -rf "$src"
}
break_file=go-lib/lint-base.sh
break_from='  git fetch --quiet --depth=1 origin "$base" 2>/dev/null ||'
break_to='  true ||'
