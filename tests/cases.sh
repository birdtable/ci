#!/usr/bin/env bash
# shellcheck disable=SC2329 # the want_* helpers are called by the cases this file sources
# The case runner of go-lib's suites (tests/go-lib, tests/deadline, tests/proof, tests/os) and
# make-lib's (tests/make-lib), and ref-against-base's (tests/ref-against-base). A suite's
# lib.sh runs: bash tests/cases.sh <suite dir> [case | <k>/<n> [list]]. Needs bash, jq and perl.
#
# <k>/<n> runs one share of the suite: of its cases in byte order, the k-th and each n-th after it. So a new case
# is in one share by itself, and the shares 1/<n> to <n>/<n> hold each case once. With list after it, the names of
# the share's cases are printed and none runs: tests/verdict/lib.sh reads them, to hold standard-test.yml to it.
#
# A case is tests/<suite>/<name>.sh, sourced, and sets:
#   check        a function that runs scripts with run and judges them with the want_* helpers
#   break_file   the file, from the repository's root, that the planted break edits
#   break_from   text that is in break_file exactly once
#   break_to     what it becomes
# Each case runs against a copy of the repository's go-lib/, make-lib/, ref-against-base/, actions/, .github/, docs/, tools/ and content/, and must be
# green; then against a copy with its planted break in place, and must be red. The line printed beside
# "ok" is the first check the break turned red.
set -euo pipefail

suite_dir=$(cd "$1" && pwd)
shift
root=$(cd "$suite_dir/../.." && pwd)
# shellcheck source=/dev/null
. "$root/tests/git-env.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

copy_repo() { # $1 destination
  mkdir -p "$1"
  local d
  for d in go-lib make-lib ref-against-base actions .github docs tools content; do
    [ -e "$root/$d" ] && cp -R "$root/$d" "$1/"
  done
  return 0
}
copy_repo "$tmp/real"

# ------------------------------------------------------------------------------------------------
# Helpers for a case's check. CI is the copy under test; work is a fresh folder each run uses as its
# working directory, which a case may fill first with in_work.

fail() {
  echo "    $*"
  failed=1
}

in_work() { # $@ a command run in the next run's working folder
  mkdir -p "$work"
  (cd "$work" && "$@")
}

put() { # $1 a file in the next run's working folder, $2... its lines (none: an empty file)
  mkdir -p "$(dirname "$work/$1")"
  if [ "$#" -gt 1 ]; then printf '%s\n' "${@:2}" >"$work/$1"; else : >"$work/$1"; fi
}

commit_work() { # $1 a message: commits all of the next run's working folder, a git repository made on
  # first use, with git's plumbing, which runs no hook, and prints the commit
  local tree parent c
  [ -d "$work/.git" ] || in_work git init -q
  in_work git add -A
  tree=$(in_work git write-tree)
  parent=$(in_work git rev-parse -q --verify HEAD) || parent=
  c=$(in_work env GIT_AUTHOR_NAME=ci GIT_AUTHOR_EMAIL=ci@example.com GIT_COMMITTER_NAME=ci \
    GIT_COMMITTER_EMAIL=ci@example.com git commit-tree "$tree" ${parent:+-p "$parent"} -m "$1")
  in_work git update-ref HEAD "$c"
  in_work git reset -q
  printf '%s' "$c"
}

stub_cmd() { # $1 a command name, $2 its bash body: a stub put first on the next run's PATH
  mkdir -p "$stub"
  printf '#!/usr/bin/env bash\n%s\n' "$2" >"$stub/$1"
  chmod +x "$stub/$1"
}

# run runs a script of the copy with a clean environment: PATH (with the case's stub folder first),
# HOME, TMPDIR, GITHUB_OUTPUT, GITHUB_STEP_SUMMARY and RUNNER_TEMP, and the NAME=value pairs given.
run() { # $1 script from the root, $2... NAME=value
  local script=$1
  shift
  mkdir -p "$work" "$stub" "$out_dir"
  : >"$out_dir/output"
  : >"$out_dir/summary"
  rm -f "$out_dir"/o.*
  status=0
  (cd "$work" && env -i PATH="$stub:$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    GITHUB_OUTPUT="$out_dir/output" GITHUB_STEP_SUMMARY="$out_dir/summary" RUNNER_TEMP="$out_dir" \
    "$@" bash "$CI/$script") >"$out_dir/log" 2>&1 || status=$?
  local line key
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in *=*) key=${line%%=*}; printf '%s' "${line#*=}" >"$out_dir/o.$key" ;; esac
  done <"$out_dir/output"
}

got() { cat "$out_dir/o.$1" 2>/dev/null || printf '<unset>'; }
log_lines() { sed 's/^/      | /' "$out_dir/log"; }

want_exit() {
  [ "$status" = "$1" ] || { fail "exit status: want $1, got $status"; log_lines; }
}
want_says() {
  grep -qF -- "$1" "$out_dir/log" || { fail "the log: want a line holding '$1'"; log_lines; }
}
want_not_says() {
  ! grep -qF -- "$1" "$out_dir/log" || fail "the log: want no line holding '$1'"
}
want_out() { # $1 output, $2 value
  [ "$(got "$1")" = "$2" ] || fail "$1: want '$2', got '$(got "$1")'"
}
want_jq() { # $1 output, $2 a jq filter that must be true of it, $3 what it says
  jq -e "$2" >/dev/null 2>&1 <<<"$(got "$1")" || fail "$1: want $3, got '$(got "$1")'"
}
want_summary() {
  grep -qF -- "$1" "$out_dir/summary" || fail "the summary: want a line holding '$1', got '$(tr '\n' '|' <"$out_dir/summary")'"
}
want_no_summary() {
  ! grep -qF -- "$1" "$out_dir/summary" || fail "the summary: want no line holding '$1'"
}

# ------------------------------------------------------------------------------------------------

# The search is perl's index, a plain text search. Bash's ${s#*"$break_from"} tries every length from 0 up, so on
# a text near the end of a file of 130 KB it took 20 to 35 seconds a case.
break_copy() { # $1 case name -> prints the broken copy, or fails saying why
  local dst=$tmp/broken.$1
  cp -R "$tmp/real" "$dst"
  [ -f "$dst/$break_file" ] || { echo "the planted break's file $break_file is not in the copy"; return 1; }
  # shellcheck disable=SC2016 # perl's own variables
  perl -e '
    my ($path, $name, $from, $to) = @ARGV;
    open(my $in, "<:raw", $path) or do { print "the planted break'\''s file $name: $!"; exit 1 };
    my $s = do { local $/; <$in> } // "";
    my $at = index($s, $from);
    if ($at < 0) { print "the planted break'\''s text is not in $name"; exit 1 }
    if (index($s, $from, $at + length $from) >= 0) { print "the planted break'\''s text is in $name more than once"; exit 1 }
    substr($s, $at, length $from) = $to;
    open(my $out, ">:raw", $path) or do { print "the planted break'\''s file $name: $!"; exit 1 };
    print $out $s;
    close($out) or do { print "the planted break'\''s file $name: $!"; exit 1 };
  ' "$dst/$break_file" "$break_file" "$break_from" "$break_to" || return 1
  printf '%s' "$dst"
}

cases=()
if [ "$#" -gt 0 ] && [[ $1 != */* ]]; then
  cases=("$suite_dir/$1.sh")
  [ -f "${cases[0]}" ] || { echo "no case $1" >&2; exit 1; }
else
  share=${1:-1/1}
  [[ $share =~ ^[1-9][0-9]?/[1-9][0-9]?$ ]] && [ "${share%/*}" -le "${share#*/}" ] ||
    { echo "no share $share: want <k>/<n>, with k from 1 to n and n under 100" >&2; exit 1; }
  k=${share%/*} n=${share#*/} i=0
  while IFS= read -r c; do
    case "$(basename "$c")" in lib.sh|common.sh|*-common.sh) continue ;; esac
    if [ $((i % n)) -eq $((k - 1)) ]; then cases+=("$c"); fi
    i=$((i + 1))
  done < <(LC_ALL=C; printf '%s\n' "$suite_dir"/*.sh)
  [ "${#cases[@]}" -gt 0 ] || { echo "the share $share holds no case of $i" >&2; exit 1; }
fi
if [ "${2:-}" = list ]; then
  for c in "${cases[@]}"; do basename "$c" .sh; done
  exit 0
fi

red=0
for c in "${cases[@]}"; do
  name=$(basename "$c" .sh)
  result=$(
    break_file='' break_from='' break_to=''
    # shellcheck source=/dev/null
    source "$c"
    CI=$tmp/real work=$tmp/$name.real/work stub=$tmp/$name.real/stub out_dir=$tmp/$name.real/out
    failed=0
    check
    [ "$failed" -eq 0 ] || exit 1
    [ -n "$break_from" ] || { echo "    no planted break"; exit 1; }
    broken=$(break_copy "$name") || { echo "    $broken"; exit 1; }
    CI=$broken work=$tmp/$name.broken/work stub=$tmp/$name.broken/stub out_dir=$tmp/$name.broken/out
    failed=0
    check >"$tmp/$name.red" 2>&1
    if [ "$failed" -eq 0 ]; then echo "    the planted break stays green"; exit 1; fi
    IFS= read -r line <"$tmp/$name.red" || true
    printf '%s' "${line#    }"
  ) && status=0 || status=$?
  if [ "$status" -eq 0 ]; then
    printf 'ok    %-26s red under its break: %s\n' "$name" "$result"
  else
    printf 'FAIL  %s\n%s\n' "$name" "$result"
    red=1
  fi
done
exit "$red"
