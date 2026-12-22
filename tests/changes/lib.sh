#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2154
# (The want* helpers are called from the case files; break_from and break_to are set there.)
# The changes action's fixtures. Each case in tests/changes/cases/ is a bash file that may define:
#
#   prepare      edits the copy of tests/changes/tree before the base commit (optional)
#   change       edits it again for the head commit
#   settings     exports INPUT_* settings for the run (optional; event, base and head are filled in)
#   stubs <dir>  writes programs into <dir>, which comes first on PATH for the run (optional)
#   check        the expectations: want, want_set, want_reason, want_no_reason, want_status
#   break_from, break_to
#                the planted break: break_from must occur exactly once in run.sh. With it replaced
#                by break_to, check must go red. A case whose break stays green is red itself.
#
# `bash tests/changes/lib.sh [<case>]`. The trees are committed with git plumbing (write-tree and
# commit-tree), which runs no hook.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
# shellcheck source=/dev/null
. "$root/tests/git-env.sh"
action=$root/actions/changes
tmp=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/changes-tests.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

export GIT_AUTHOR_NAME=fixture GIT_AUTHOR_EMAIL=fixture@example.com
export GIT_COMMITTER_NAME=fixture GIT_COMMITTER_EMAIL=fixture@example.com
export GIT_AUTHOR_DATE='2026-01-01T00:00:00Z' GIT_COMMITTER_DATE='2026-01-01T00:00:00Z'

# ---------------------------------------------------------------------------------------------------
# Expectations, used by a case's check. Each prints what differs and marks the case red.

failed=0
out_dir=''
fail() { printf '    %s\n' "$*"; failed=1; }

got() { # $1 output name -> its value, or <unset>
	if [ -f "$out_dir/o.$1" ]; then cat "$out_dir/o.$1"; else printf '<unset>'; fi
}

want() { # $1 output, $2 value
	local v
	v=$(got "$1")
	[ "$v" = "$2" ] || fail "$1: want '$2', got '$v'"
}

want_set() { # $1 output, $2 space-separated entries: the same entries in any order
	local v a b
	v=$(got "$1")
	a=$(tr ' ' '\n' <<<"$2" | awk NF | LC_ALL=C sort -u)
	b=$(tr ' ' '\n' <<<"$v" | awk NF | LC_ALL=C sort -u)
	[ "$a" = "$b" ] || fail "$1: want {$2}, got {$v}"
}

want_has() { # $1 output, $2 entry that must be among its space-separated entries
	case " $(got "$1") " in *" $2 "*) ;; *) fail "$1: want it to hold $2, got '$(got "$1")'" ;; esac
}

want_reason() { # $1 text that must appear in the reason
	case $(got reason) in *"$1"*) ;; *) fail "reason: want it to hold '$1'"; sed 's/^/      | /' "$out_dir/o.reason" 2>/dev/null || true ;; esac
}

want_no_reason() { # $1 text that must not appear in the reason
	case $(got reason) in *"$1"*) fail "reason: want it not to hold '$1'" ;; esac
}

want_status() { # $1 the exit status of run.sh
	local s
	s=$(cat "$out_dir/status")
	[ "$s" = "$1" ] || { fail "exit status: want $1, got $s"; sed 's/^/      | /' "$out_dir/log"; }
}

# ---------------------------------------------------------------------------------------------------
# One run of one case, against the action in $2. Writes $out_dir/{log,status,o.<name>}.

parse_outputs() { # $1 a GITHUB_OUTPUT file
	local line key delim
	while IFS= read -r line || [ -n "$line" ]; do
		case $line in
		*'<<'*)
			key=${line%%<<*}
			delim=${line#*<<}
			: >"$out_dir/o.$key"
			local first=1
			while IFS= read -r line; do
				[ "$line" = "$delim" ] && break
				if [ "$first" = 1 ]; then first=0; else printf '\n' >>"$out_dir/o.$key"; fi
				printf '%s' "$line" >>"$out_dir/o.$key"
			done
			;;
		*=*) printf '%s' "${line#*=}" >"$out_dir/o.${line%%=*}" ;;
		esac
	done <"$1"
}

commit_tree() { # $1 message, $2 parent or '' -> prints the commit
	local tree
	git add -A
	tree=$(git write-tree)
	if [ -n "$2" ]; then git commit-tree "$tree" -p "$2" -m "$1"; else git commit-tree "$tree" -m "$1"; fi
}

run_case() { # $1 case file, $2 action dir, $3 label
	local name base head status repo
	name=$(basename "$1" .sh)
	out_dir=$tmp/$name.$3
	repo=$out_dir/repo
	mkdir -p "$repo" "$out_dir/stub" "$out_dir/runner"
	cp -R "$here/tree/." "$repo/"
	(
		cd "$repo"
		git init -q
		if declare -F prepare >/dev/null; then prepare; fi
		base=$(commit_tree base '')
		git update-ref HEAD "$base"
		change
		head=$(commit_tree head "$base")
		git update-ref HEAD "$head"
		printf '%s %s\n' "$base" "$head" >"$out_dir/commits"
	) >"$out_dir/setup.log" 2>&1 || { echo "    setup failed:"; sed 's/^/      | /' "$out_dir/setup.log"; return 1; }
	read -r base head <"$out_dir/commits"
	if declare -F stubs >/dev/null; then stubs "$out_dir/stub"; fi
	: >"$out_dir/output"
	status=0
	(
		cd "$repo"
		while IFS= read -r v; do unset "$v"; done < <(compgen -e | awk '/^INPUT_/')
		export INPUT_EVENT=pull_request INPUT_BASE="$base" INPUT_HEAD="$head"
		export GITHUB_OUTPUT="$out_dir/output" GITHUB_STEP_SUMMARY=/dev/null RUNNER_TEMP="$out_dir/runner"
		if declare -F settings >/dev/null; then settings; fi
		PATH="$out_dir/stub:$PATH" bash "$2/run.sh"
	) >"$out_dir/log" 2>&1 || status=$?
	printf '%s' "$status" >"$out_dir/status"
	parse_outputs "$out_dir/output"
}

# break_action copies the action to $tmp/broken.<name> with break_from replaced by break_to.
break_action() { # $1 case name -> prints the copy's dir, or fails
	local dst=$tmp/broken.$1 s rest
	mkdir -p "$dst"
	cp -R "$action/." "$dst/"
	s=$(cat "$action/run.sh"; printf x)
	s=${s%x}
	case $s in *"$break_from"*) ;; *) echo "    the planted break's text is not in run.sh" >&2; return 1 ;; esac
	rest=${s#*"$break_from"}
	case $rest in *"$break_from"*) echo "    the planted break's text is in run.sh more than once" >&2; return 1 ;; esac
	printf '%s' "${s%%"$break_from"*}$break_to$rest" >"$dst/run.sh"
	printf '%s' "$dst"
}

# ---------------------------------------------------------------------------------------------------

cases=()
if [ "$#" -gt 0 ]; then
	cases=("$here/cases/$1.sh")
	[ -f "${cases[0]}" ] || { echo "no case $1" >&2; exit 1; }
else
	for c in "$here"/cases/*.sh; do cases+=("$c"); done
fi

red=0
for c in "${cases[@]}"; do
	name=$(basename "$c" .sh)
	result=$(
		# shellcheck source=/dev/null
		source "$c"
		failed=0
		run_case "$c" "$action" real || exit 1
		check
		[ "$failed" -eq 0 ] || exit 1
		if [ -z "${break_from:-}" ]; then echo "    no planted break"; exit 1; fi
		broken=$(break_action "$name") || exit 1
		failed=0
		run_case "$c" "$broken" broken >/dev/null 2>&1 || { echo "    setup failed in the broken run"; exit 1; }
		check >"$tmp/$name.red"
		if [ "$failed" -eq 0 ]; then echo "    the planted break stays green"; exit 1; fi
		# The red line: the first check the break turned red, shown beside "ok".
		IFS= read -r line <"$tmp/$name.red" || true
		printf '%s' "${line#    }"
		exit 0
	) && status=0 || status=$?
	if [ "$status" -eq 0 ]; then
		printf 'ok    %-28s red under its break: %s\n' "$name" "$result"
	else
		printf 'FAIL  %s\n%s\n' "$name" "$result"
		red=1
	fi
done
exit "$red"
