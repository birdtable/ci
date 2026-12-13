# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-check job runs its task once, by name; a red task is a red job that names the check, and a
# repository with no task runner is told so.
# A lint config that holds new-from-rev names a commit a shallow checkout lacks: the job fetches it from origin at
# depth 1, and where it cannot, it is red and says so rather than let the lint report every older finding.
baseline_case() {
  local src=$work.src base
  rm -rf "$src" "$work"
  mkdir -p "$src"
  (cd "$src" && git init -q && echo a >a && git add a &&
    GIT_AUTHOR_NAME=ci GIT_AUTHOR_EMAIL=ci@example.com GIT_COMMITTER_NAME=ci GIT_COMMITTER_EMAIL=ci@example.com git commit -q -m base) ||
    fail "baseline: could not make the origin"
  base=$(git -C "$src" rev-parse HEAD)
  in_work git init -q
  in_work git remote add origin "$src"
  put .golangci.yml "issues:" "  new-from-rev: $base # the commit before the adoption"
  stub_cmd task 'echo "task $*" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest" "CALLS=$work/calls"
  want_exit 0
  in_work git cat-file -e "$base^{commit}" || fail "baseline: the commit new-from-rev names was not fetched"
  in_work git cat-file -e "$base^{commit}" && rm -rf "$src" && rm -rf "$work/.git" && in_work git init -q
  in_work git remote add origin "$work.nowhere"
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest" "CALLS=$work/calls"
  want_exit 1
  want_says "the lint config's new-from-rev is $base, which this checkout lacks and cannot fetch"
  rm -f "$work/.golangci.yml"
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest" "CALLS=$work/calls"
  want_exit 0
}

check() {
  stub_cmd task 'echo "task $* deadline=$CI_JOB_DEADLINE" >>"$CALLS"'
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest" "CALLS=$work/calls"
  want_exit 0
  grep -qE '^task shards deadline=[0-9T:-]+Z$' "$work/calls" || fail "task: want shards with its deadline, got '$(cat "$work/calls")'"
  stub_cmd task 'exit 3'
  run go-lib/extra-check.sh TASK=shards "JOB=extra-check shards ubuntu-latest"
  want_exit 1
  want_says 'extra-check shards ubuntu-latest: task shards failed'
  baseline_case
}
break_file=go-lib/extra-check.sh
break_from='$cmd "$TASK" || bad'
break_to='$cmd "$TASK" || true || bad'
