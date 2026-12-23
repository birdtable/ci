#!/usr/bin/env bash
# Which macOS jobs of canary.yml or standard-test.yml a change needs: those that read a file it changes.
# The table is units.txt beside this file. docs/canary.md, "macOS jobs".
#
# In (environment): BASE and HEAD, two commits of the repository in the working directory; WORKFLOW,
# canary.yml or standard-test.yml. The mac-units job of each workflow runs the BASE's copy of this file,
# and the table is read at BASE too, so a pull request cannot shorten its own list.
#
# Out: to $GITHUB_OUTPUT (stdout when unset) units={"<job>":"yes" or "no"}, skip=<JSON list of the jobs
# that are "no">, and line=<one line for the summary>. Every doubt is a "yes" for every job. The answers
# are strings because an expression reads a missing one as equal to false: a job asks for != 'no'.
#
# Written for bash 3.2 and later. No git command runs in a pipe: its exit status is read on its own.
set -euo pipefail
set -f # a glob here is data

base=${BASE:-}
head=${HEAD:-}
workflow=${WORKFLOW:-}
table=tools/mac-units/units.txt
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/mac-units.XXXXXX")
trap 'rm -rf "$work"' EXIT

why='' # the first doubt
doubt() { # $1 the reason, for the summary; $2 the file it is about, for the log alone
  [ -n "$why" ] || why=$1
  printf 'mac-units: every job runs: %s%s\n' "$1" "${2:+: $(printf '%q' "$2")}"
}

names_read=false
if ! [[ $base =~ ^[0-9a-f]{40}$ && $head =~ ^[0-9a-f]{40}$ ]]; then
  doubt 'the base or the head is not a full commit id'
elif ! git show "$base:$table" >"$work/table" 2>"$work/err"; then
  doubt 'the base has no table'
# --no-renames gives a renamed file's old name and its new one.
elif ! git diff --name-only --no-renames -z "$base...$head" >"$work/names" 2>"$work/err"; then
  doubt 'git cannot say what changed'
elif [ ! -s "$work/names" ]; then
  doubt 'no changed file was found'
else
  names_read=true
fi

# rows: one "<workflow> <job> <glob>" a line; a none line's are "none none <glob>".
units=' '
: >"$work/rows"
if [ -f "$work/table" ]; then
  while read -r first rest || [ -n "$first" ]; do
    case $first in
    '' | '#'*) continue ;;
    none) unit=none globs=$rest ;;
    canary.yml | standard-test.yml)
      read -r unit globs <<<"$rest"
      [[ $unit =~ ^[a-z][a-z0-9-]*$ ]] || { doubt 'the table has a line that cannot be read'; continue; }
      if [ "$first" = "$workflow" ]; then
        case $units in *" $unit "*) ;; *) units="$units$unit " ;; esac
      fi
      ;;
    *) doubt 'the table has a line that cannot be read'; continue ;;
    esac
    [ -n "$globs" ] || doubt 'the table has a line with no file'
    for glob in $globs; do
      case ${glob%/\*\*} in
      '' | /* | *['*?[']*) doubt 'the table has a glob that is not a path or a folder with /** after it' ;;
      *) printf '%s %s %s\n' "$first" "$unit" "$glob" >>"$work/rows" ;;
      esac
    done
  done <"$work/table"
  [ "$units" != ' ' ] || doubt "the table has no job of this workflow"
fi

count=0
needed=' '
if $names_read; then
  while IFS= read -r -d '' file; do
    count=$((count + 1))
    case $file in
    .github/workflows/canary.yml | .github/workflows/standard-test.yml | tools/mac-units/*)
      doubt 'the workflows, the table or its script changed' "$file"
      continue
      ;;
    esac
    known=false
    while read -r of unit glob; do
      case $glob in
      */\*\*) [ "${file#"${glob%\*\*}"}" != "$file" ] || continue ;;
      *) [ "$file" = "$glob" ] || continue ;;
      esac
      known=true
      [ "$of" = "$workflow" ] || continue
      case $needed in *" $unit "*) ;; *) needed="$needed$unit " ;; esac
    done <"$work/rows"
    $known || doubt 'a changed file is in no line of the table' "$file"
  done <"$work/names"
fi

json='' skip='' left=''
for unit in $units; do
  answer=yes
  if [ -z "$why" ]; then
    case $needed in *" $unit "*) ;; *) answer=no ;; esac
  fi
  json="$json${json:+,}\"$unit\":\"$answer\""
  if [ "$answer" = no ]; then
    skip="$skip${skip:+,}\"$unit\""
    left="$left${left:+, }$unit"
  fi
done

if [ -n "$why" ]; then
  line="macOS: every job runs: $why"
elif [ -n "$left" ]; then
  line="macOS left out of $left: none of the $count changed files is one they read"
else
  line='macOS: every job runs: each reads a changed file'
fi
echo "mac-units: $line"
{
  echo "units={$json}"
  echo "skip=[$skip]"
  echo "line=$line"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
