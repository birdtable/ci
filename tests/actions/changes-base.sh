# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The changes action's base fetch: with GH_TOKEN empty (a public repository) git fetches with no credential;
# with GH_TOKEN set (private or internal) the token reaches git's extra header alone, never an argument, a
# log line or the output, and a failed fetch says so without it and stays green (run.sh then runs everything).
# A base that is not 40 hex, or a commit already present, fetches nothing.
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
  # git, logged on a fetch: its arguments, and the extra header's key and scheme (never the encoded secret).
  stub_cmd git "[ \"\$1\" != fetch ] || echo \"git \$* key=\${GIT_CONFIG_KEY_0:-none} value=\${GIT_CONFIG_VALUE_0%% *}\" >>\"\$GIT_LOG\"; exec $real_git \"\$@\""

  # A public repository: fetched with no credential.
  fresh_clone "$src"
  : >"$work.log"
  run actions/changes/base.sh "INPUT_BASE=$base" "GIT_LOG=$work.log"
  want_exit 0
  in_work git cat-file -e "$base^{commit}" || fail "no token: the base was not fetched"
  grep -qxF "git fetch --no-tags --depth=1 origin $base key=none value=" "$work.log" ||
    fail "no token: want a fetch with no credential, got '$(cat "$work.log")'"

  # A private repository: the token in git's extra header alone.
  fresh_clone "$src"
  : >"$work.log"
  run actions/changes/base.sh "INPUT_BASE=$base" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test SERVER_URL=https://github.com
  want_exit 0
  in_work git cat-file -e "$base^{commit}" || fail "with a token: the base was not fetched"
  grep -qxF "git fetch --no-tags --depth=1 origin $base key=http.https://github.com/.extraheader value=AUTHORIZATION:" "$work.log" ||
    fail "with a token: want it in git's extra header, got '$(cat "$work.log")'"
  ! grep -q fake-token-for-test "$work.log" || fail "the token reached git's arguments"
  want_not_says fake-token-for-test

  # Present already, or not a commit's name: no fetch.
  : >"$work.log"
  run actions/changes/base.sh "INPUT_BASE=$base" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 0
  [ ! -s "$work.log" ] || fail "the base present: want no fetch, got '$(cat "$work.log")'"
  run actions/changes/base.sh "INPUT_BASE=--upload-pack=x" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 0
  [ ! -s "$work.log" ] || fail "a base that is not 40 hex: want no fetch, got '$(cat "$work.log")'"

  # An origin that cannot answer: green, said, and the token not printed.
  fresh_clone "$work.nowhere"
  run actions/changes/base.sh "INPUT_BASE=$base" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 0
  want_says 'changes: the base commit could not be fetched'
  want_not_says fake-token-for-test
  rm -rf "$src" "$work.log"
}
break_file=actions/changes/base.sh
break_from='if [ -n "${GH_TOKEN:-}" ]; then'
break_to='if false; then'
