# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# golden-head.sh in a repository that is not public: with GH_TOKEN set, ls-remote sends the token in git's
# extra header alone, never in an argument, and never prints it; with GH_TOKEN empty (a public repository)
# ls-remote sends nothing, as before.
check() {
  local real_git
  real_git=$(command -v git)
  put README.md 'caller'
  c=$(commit_work 'first')
  in_work git update-ref refs/heads/feature/x "$c"
  # git, logged: its arguments, and the extra header's key and scheme (never the encoded secret).
  stub_cmd git "echo \"git \$* key=\${GIT_CONFIG_KEY_0:-none} value=\${GIT_CONFIG_VALUE_0%% *}\" >>\"\$GIT_LOG\"; exec $real_git \"\$@\""

  : >"$work.log"
  run go-lib/golden-head.sh BRANCH=feature/x "REPO_URL=$work" "GIT_LOG=$work.log"
  want_exit 0
  want_out sha "$c"
  grep -qxF "git ls-remote $work refs/heads/feature/x key=none value=" "$work.log" ||
    fail "a public repository: want ls-remote with no credential, got '$(cat "$work.log")'"

  : >"$work.log"
  run go-lib/golden-head.sh BRANCH=feature/x "REPO_URL=$work" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test SERVER_URL=https://github.com
  want_exit 0
  want_out sha "$c"
  grep -qxF "git ls-remote $work refs/heads/feature/x key=http.https://github.com/.extraheader value=AUTHORIZATION:" "$work.log" ||
    fail "a private repository: want the token in git's extra header, got '$(cat "$work.log")'"
  ! grep -q fake-token-for-test "$work.log" || fail "the token reached git's arguments"
  want_not_says fake-token-for-test

  run go-lib/golden-head.sh BRANCH=feature/x "REPO_URL=$work/nowhere" "GIT_LOG=$work.log" GH_TOKEN=fake-token-for-test
  want_exit 1
  want_says 'golden-update: git ls-remote failed, so nothing runs'
  want_not_says fake-token-for-test
  rm -f "$stub/git" "$work.log"
}
break_file=go-lib/golden-head.sh
break_from='  if [ -n "${GH_TOKEN:-}" ]; then'
break_to='  if false; then'
