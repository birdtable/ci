#!/usr/bin/env bash
# The changes action: reads a pull request's diff and decides what the rest of the run tests.
#
# The contract is docs/selection.md: its inputs, outputs, sorting table, reason format and ten fail-safe
# rules. Every doubt runs everything, and nothing turns "everything" back.
#
# Written for bash 3.2 and later (no associative arrays, no mapfile), so it runs as it is on every
# runner. No command whose answer decides anything runs in a pipe: each writes a file, and its exit
# status is read on its own (rule 5).
set -euo pipefail
set -f            # no pathname expansion anywhere: globs here are data
nl=$'\n'
tab=$'\t'
IFS=$nl

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/changes.XXXXXX")
trap 'rm -rf "$work"' EXIT
out_file=${GITHUB_OUTPUT:-$work/output}
summary_file=${GITHUB_STEP_SUMMARY:-/dev/null}

# ---------------------------------------------------------------------------------------------------
# Small helpers. A "set" is a newline-terminated list of lines.

has() { case "$nl$1" in *"$nl$2$nl"*) return 0 ;; esac; return 1; }

# esc sets _e to $1 with every control character and backslash escaped (\n, \t, \\, \xHH), so text
# from the pull request prints as one line and never as a workflow command or an output line.
esc() {
	_e=$1
	case $_e in *[[:cntrl:]]* | *\\*) ;; *) return 0 ;; esac
	local i c out='' hex
	for ((i = 0; i < ${#1}; i++)); do
		c=${1:i:1}
		case $c in
		\\) out="$out\\\\" ;;
		"$nl") out="$out\\n" ;;
		"$tab") out="$out\\t" ;;
		[[:cntrl:]]) printf -v hex '%02X' "'$c"; out="$out\\x$hex" ;;
		*) out="$out$c" ;;
		esac
	done
	_e=$out
}

refuse() {
	esc "$*"
	printf 'changes: refused: %s\n' "$_e" >&2
	printf '::error::changes: refused: %s\n' "$_e"
	exit 1
}

full_reasons=''
everything() { has "$full_reasons" "$1" || full_reasons="$full_reasons$1$nl"; }

# list_from prints a multi-line setting one entry a line: trimmed, blank and # lines dropped.
list_from() {
	local line
	for line in $1; do
		line=${line#"${line%%[![:space:]]*}"}
		line=${line%"${line##*[![:space:]]}"}
		case $line in '' | '#'*) continue ;; esac
		printf '%s\n' "$line"
	done
}

# glob_re turns a glob (`*` stays in a folder, `**` crosses folders) into an ERE, unanchored.
glob_re() {
	local g=$1 re='' i c
	for ((i = 0; i < ${#g}; i++)); do
		c=${g:i:1}
		case $c in
		'*')
			if [ "${g:i+1:1}" = '*' ]; then
				if [ "${g:i+2:1}" = / ]; then re="$re(.*/)?"; i=$((i + 2)); else re="$re.*"; i=$((i + 1)); fi
			else
				re="${re}[^/]*"
			fi
			;;
		'?') re="${re}[^/]" ;;
		'.' | '+' | '(' | ')' | '|' | '^' | '$' | '{' | '}' | '[' | ']' | \\) re="$re\\$c" ;;
		*) re="$re$c" ;;
		esac
	done
	printf '%s' "$re"
}

# list_re turns a list of globs into one anchored ERE; an empty list gives the empty string, which
# matches nothing (see matches).
list_re() {
	local g re=''
	for g in $1; do
		if [ -z "$re" ]; then re=$(glob_re "$g"); else re="$re|$(glob_re "$g")"; fi
	done
	[ -n "$re" ] && printf '^(%s)$' "$re"
	return 0
}

matches() { [ -n "$2" ] && [[ $1 =~ $2 ]]; }

# json_list prints a JSON list of strings one item a line, or refuses.
json_list() {
	local status=0
	jq -r 'if type == "array" and all(.[]; type == "string") then .[] else error("not a list") end' \
		>"$work/json" 2>/dev/null <<<"$2" || status=$?
	[ "$status" -eq 0 ] || refuse "$1 is not a JSON list"
	cat "$work/json"
}

# dir_of sets _d to a path's folder, "." for the root. No subshell: it runs once a file.
dir_of() { case $1 in */*) _d=${1%/*} ;; *) _d=. ;; esac; }

# ignored: a folder Go does not build (testdata, or a part starting with . or _).
ignored() {
	local part
	[ "$1" = . ] && return 1
	IFS=/
	for part in $1; do
		case $part in testdata | .* | _*) IFS=$nl; return 0 ;; esac
	done
	IFS=$nl
	return 1
}

clean_path() { # strips ./ and trailing /, "." for the root
	local p=${1#./}
	p=${p%/}
	[ -z "$p" ] && p=.
	printf '%s' "$p"
}

# ---------------------------------------------------------------------------------------------------
# Inputs, and the refusals that keep a wrong setting from narrowing a run.

sel=${INPUT_SELECT:-auto}
select_command=${INPUT_SELECT_COMMAND:-}
domains_file=$(clean_path "${INPUT_DOMAINS_FILE:-.github/ci/domains.txt}")
race_file=${INPUT_RACE_FILE:-}
[ -n "$race_file" ] && race_file=$(clean_path "$race_file")
macos=${INPUT_MACOS:-always}
batch_branch=${INPUT_BATCH_BRANCH:-}
event=${INPUT_EVENT:-}
base=${INPUT_BASE:-}
head=${INPUT_HEAD:-}
head_ref=${INPUT_HEAD_REF:-}

case $sel in auto | domain | package | module | paths | off) ;; *) refuse "select is not one of auto domain package module paths off" ;; esac
case $macos in always | auto | label | never) ;; *) refuse "macos is not one of always auto label never" ;; esac

modules=''
for m in $(json_list modules "${INPUT_MODULES:-[\".\"]}"); do modules="$modules$(clean_path "$m")$nl"; done
[ -n "$modules" ] || refuse "modules is empty"
os_pr=$(json_list os-pr "${INPUT_OS_PR:-[\"ubuntu-latest\", \"windows-latest\"]}")
os_label=$(json_list os-label "${INPUT_OS_LABEL:-[\"macos-latest\", \"windows-latest\"]}")
build_targets=$(json_list build-targets "${INPUT_BUILD_TARGETS:-[]}")
# The graph is read once per system and joined (graph/main.go): the three a run tests, and each target.
GRAPH_SYSTEMS=linux/amd64,windows/amd64,darwin/arm64
for t in $build_targets; do
	[[ $t =~ ^[a-z0-9]+/[a-z0-9]+$ ]] || refuse "build-targets entry is not goos/goarch"
	GRAPH_SYSTEMS="$GRAPH_SYSTEMS,$t"
done
export GRAPH_SYSTEMS
# Each list ends in a newline, as has() reads it: $(...) drops the last one.
labels="$(json_list labels "${INPUT_LABELS:-[]}")$nl"

# label-implies: a label that adds others, read once from the pull request's own labels, so a chain is
# not followed. Only ci: signal labels, as a key and as a value: a caller cannot make a label of its
# own, or any other, stand for one. {} (the default) adds none.
label_implies_json=${INPUT_LABEL_IMPLIES:-}
[ -n "$label_implies_json" ] || label_implies_json='{}'
label_implies=$(jq -r '
	def signal: type == "string" and test("^ci:[A-Za-z0-9._:-]+$");
	if type == "object" and all(to_entries[]; (.key | signal) and (.value | type == "array" and all(.[]; signal)))
	then to_entries[] | .key as $k | .value[] | "\($k) \(.)"
	else error("shape") end' <<<"$label_implies_json" 2>/dev/null) ||
	refuse "label-implies is not a JSON object from a ci: label to a list of ci: labels"
label_added=''
for pair in $label_implies; do
	if has "$labels" "${pair% *}" && ! has "$labels$label_added" "${pair#* }"; then label_added="$label_added${pair#* }$nl"; fi
done
labels_given=$labels
labels="$labels$label_added"

default_tree_wide="go.mod${nl}go.sum$nl**/go.mod$nl**/go.sum${nl}tools/**${nl}Taskfile.yml${nl}Makefile$nl.github/**"
default_deps="go.mod${nl}go.sum$nl**/go.mod$nl**/go.sum${nl}tools/**"
default_docs="docs/**$nl**/*.md"
default_non_code="CHANGELOG.md$nl.changes/**$nl**/*.png$nl**/*.jpg$nl**/*.jpeg$nl**/*.gif$nl**/*.svg$nl**/*.webp$nl**/*.ico"
default_checks="lint .golangci*${nl}api api/**"

settings_files="$domains_file$nl"
[ -n "$race_file" ] && settings_files="$settings_files$race_file$nl"
# select-command needs no entry here, but not because it runs at the base: the base holds the selector's
# files, while the command string is read from the caller's workflow at the head. What stops a pull
# request from changing that string is .github/** in default_tree_wide: such a change runs everything
# before any selector runs. Never drop that entry on the belief that the base holds the command.

tree_wide_list="$default_tree_wide$nl$(list_from "${INPUT_TREE_WIDE:-}")$nl$settings_files"
tree_wide_re=$(list_re "$(list_from "$tree_wide_list")")
caller_deps=$(list_from "${INPUT_DEPS:-}")
caller_docs=$(list_from "${INPUT_DOCS:-}")
caller_non_code=$(list_from "${INPUT_NON_CODE:-}")
deps_re=$(list_re "$(list_from "$default_deps$nl$caller_deps")")
docs_re=$(list_re "$(list_from "$default_docs$nl$caller_docs")")
non_code_re=$(list_re "$(list_from "$default_non_code$nl$caller_non_code")")
# A caller's own glob in rows 4 to 7 never takes a file out of its package (docs/selection.md, Inputs).
caller_globs="$caller_deps$nl$caller_docs$nl$caller_non_code$nl"

# whole-tree-checks: "<check> <glob>" lines; one ERE per check name, in order of first appearance.
check_names=''
check_res=''      # one "<name><tab><ERE>" line per check
n=0
check_lines=''
# "extra-check:<task>" is the name of go-lib's path-gated extra-checks entry.
check_name_re='^([a-z0-9-]+|extra-check:[A-Za-z0-9_:./-]+)$'
add_check_line() { # $1 line, $2 its number in the setting
	local cname cglob crest
	IFS=' ' read -r cname cglob crest <<<"$1" || true
	if [ -z "${cglob:-}" ] || [ -n "${crest:-}" ] || ! [[ $cname =~ $check_name_re ]]; then
		refuse "whole-tree-checks line $2 is not \"<check> <glob>\""
	fi
	has "$check_names" "$cname" || check_names="$check_names$cname$nl"
	check_lines="$check_lines$cname$tab$cglob$nl"
	case $cname in
	extra-check:*) ;; # asks whether a file changed, and places none
	*) [ "$2" -gt 0 ] && caller_globs="$caller_globs$cglob$nl" ;;
	esac
	return 0
}
for line in $default_checks; do add_check_line "$line" 0; done
while IFS= read -r line || [ -n "$line" ]; do
	n=$((n + 1))
	line=${line#"${line%%[![:space:]]*}"}
	case $line in '' | '#'*) continue ;; esac
	add_check_line "$line" "$n"
done <<<"${INPUT_WHOLE_TREE_CHECKS:-}"
caller_re=$(list_re "$(list_from "$caller_globs")")
for cname in $check_names; do
	globs=''
	for line in $check_lines; do
		case $line in "$cname$tab"*) globs="$globs${line#*"$tab"}$nl" ;; esac
	done
	check_res="$check_res$cname$tab$(list_re "$globs")$nl"
done

# ---------------------------------------------------------------------------------------------------
# Rule 4: only an ordinary pull request is narrowed.

case $event in
pull_request | pull_request_target) ;;
*) everything "rule 4: the event is ${event:-not given}" ;;
esac
if [ -n "$batch_branch" ] && [ -n "$head_ref" ] && [[ $head_ref =~ $(list_re "$batch_branch") ]]; then
	esc "$head_ref"
	everything "rule 4: a batch ($_e)"
fi
has "$labels" ci:full && everything "rule 4: labelled ci:full"
[ "$sel" = off ] && everything "select is off"

is_pr=false
case $event in pull_request | pull_request_target) is_pr=true ;; esac
if $is_pr; then
	[[ $base =~ ^[0-9a-f]{40}$ ]] || refuse "base is not 40 hex characters"
	[[ $head =~ ^[0-9a-f]{40}$ ]] || refuse "head is not 40 hex characters"
fi

# ---------------------------------------------------------------------------------------------------
# The settings, read from the base commit (rule 7).

settings_rev=${base:-HEAD}
[ -n "$settings_rev" ] || settings_rev=HEAD

read_at() { # $1 rev, $2 path -> file $3; returns 1 when the path is not there
	local status=0
	git cat-file -e "$1:$2" 2>/dev/null || status=$?
	[ "$status" -eq 0 ] || return 1
	git show "$1:$2" >"$3"
}

domains_lines=''  # "<domain> <path>" lines, in order
domain_names=''
domain_parts='' # "<domain> <N>" lines, for each domain a line gives parts=N
have_domains=false
if read_at "$settings_rev" "$domains_file" "$work/domains"; then
	have_domains=true
	seen_paths=''
	while IFS= read -r line || [ -n "$line" ]; do
		line=${line#"${line%%[![:space:]]*}"}
		case $line in '' | '#'*) continue ;; esac
		IFS=' ' read -r dname dpath drest <<<"$line" || true
		dparts=''
		if [[ $drest =~ ^parts=([1-9]|1[0-9]|20)$ ]]; then dparts=${BASH_REMATCH[1]} drest=''; fi
		[ -n "$dpath" ] && [ -z "$drest" ] || refuse "$domains_file: \"$line\" is not \"<domain> <path> [parts=1..20]\""
		if [ -n "$dparts" ]; then
			# The name goes into each part's record and artifact names.
			[[ $dname =~ ^[A-Za-z0-9._-]+$ ]] || refuse "$domains_file: $dname takes parts, so its name is letters, digits, . _ and - alone"
			for prior in $domain_parts; do
				if [ "${prior%% *}" = "$dname" ] && [ "${prior#* }" != "$dparts" ]; then
					refuse "$domains_file: $dname is given parts=${prior#* } and parts=$dparts"
				fi
			done
			has "$domain_parts" "$dname $dparts" || domain_parts="$domain_parts$dname $dparts$nl"
		fi
		dpath=$(clean_path "$dpath")
		for prior in $seen_paths; do
			if [ "${prior#* }" = "$dpath" ] && [ "${prior%% *}" != "$dname" ]; then
				refuse "${prior%% *} and $dname both hold $dpath"
			fi
		done
		seen_paths="$seen_paths$dname $dpath$nl"
		domains_lines="$domains_lines$dname $dpath$nl"
		has "$domain_names" "$dname" || domain_names="$domain_names$dname$nl"
	done <"$work/domains"
fi

race_list=''
have_race=false
if [ -n "$race_file" ] && read_at "$settings_rev" "$race_file" "$work/race"; then
	have_race=true
	while IFS= read -r line || [ -n "$line" ]; do
		line=${line#"${line%%[![:space:]]*}"}
		line=${line%"${line##*[![:space:]]}"}
		case $line in '' | '#'*) continue ;; esac
		race_list="$race_list$(clean_path "$line")$nl"
	done <"$work/race"
fi

# The grain.
go_repo=false
for m in $modules; do [ -f "$m/go.mod" ] && go_repo=true; done
grain=$sel
if [ "$sel" = auto ]; then
	if $have_domains; then grain=domain; elif $go_repo; then grain=package; else grain=paths; fi
fi
[ "$sel" = domain ] && ! $have_domains && refuse "select is domain, and $domains_file does not exist at the base commit"
if [ "$grain" = package ] || { [ "$grain" != domain ] && [ "$grain" != paths ] && ! $have_domains; }; then
	domains_lines="all ...$nl"
	domain_parts=''
	domain_names="all$nl"
fi

# A caller's non-code glob must not match code (the defaults are ordered behind package data).
if [ -n "$caller_non_code" ] && $is_pr; then
	caller_non_code_re=$(list_re "$caller_non_code")
	for rev in "$base" "$head"; do
		status=0
		git ls-tree -r --name-only -z "$rev" >"$work/tree.$rev" || status=$?
		[ "$status" -eq 0 ] || refuse "the tree of $rev could not be read to check the non-code globs (git ls-tree exited $status)"
		while IFS= read -r -d '' f; do
			matches "$f" "$caller_non_code_re" || continue
			case $f in *.go | testdata/* | */testdata/* | .github/workflows/*)
				refuse "non-code glob matches $f, which is code" ;;
			esac
			matches "$f" "$tree_wide_re" && refuse "non-code glob matches $f, which is code"
		done <"$work/tree.$rev"
	done
fi

# ---------------------------------------------------------------------------------------------------
# Rule 1: the diff, read from a file, never through a pipe. --no-renames counts a rename under both names.

changed_count=0
changed_shown=''
: >"$work/changed"
if [ -z "$full_reasons" ]; then
	status=0
	git diff --name-only --no-renames -z "$base" "$head" >"$work/changed" 2>"$work/diff.err" || status=$?
	if [ "$status" -ne 0 ]; then
		everything "rule 1: the diff could not be read (git diff exited $status)"
	elif ! [ -s "$work/changed" ]; then
		everything "rule 1: the diff is empty"
	fi
fi

# The files at the base and the head, for the owning directory.
go_dirs=''
gomod_dirs=''
head_files_file=$work/head.files
if [ -z "$full_reasons" ]; then
	for rev in "$base" "$head"; do
		status=0
		git ls-tree -r --name-only -z "$rev" >"$work/files.$rev" || status=$?
		[ "$status" -eq 0 ] || everything "rule 1: the tree of $rev could not be read (git ls-tree exited $status)"
	done
	cp "$work/files.$head" "$head_files_file"
	for rev in "$base" "$head"; do
		while IFS= read -r -d '' f; do
			case $f in
			*.go) dir_of "$f"; ignored "$_d" || has "$go_dirs" "$_d" || go_dirs="$go_dirs$_d$nl" ;;
			go.mod) has "$gomod_dirs" . || gomod_dirs="$gomod_dirs.$nl" ;;
			*/go.mod) has "$gomod_dirs" "${f%/go.mod}" || gomod_dirs="$gomod_dirs${f%/go.mod}$nl" ;;
			esac
		done <"$work/files.$rev"
	done
	# The files the head deletes: only these can have been embedded at the base alone.
	status=0
	git diff --name-only --no-renames --diff-filter=D -z "$base" "$head" >"$work/deleted" || status=$?
	[ "$status" -eq 0 ] || everything "rule 1: the diff could not be read (git diff exited $status)"
	deleted=$(tr '\0' '\n' <"$work/deleted")$nl
	# The graph is read from the working tree, so it must be the head.
	status=0
	git rev-parse HEAD >"$work/checkout" || status=$?
	if [ "$status" -ne 0 ] || [ "$(cat "$work/checkout")" != "$head" ]; then
		everything "rule 2: the checkout is not the head commit $head"
	fi
fi

# module_of prints the module (one of `modules`) a folder belongs to: its nearest go.mod. Empty when that
# go.mod is not one of `modules`, or there is none.
module_of() {
	local d=$1
	while :; do
		if has "$gomod_dirs" "$d"; then
			has "$modules" "$d" && printf '%s' "$d"
			return 0
		fi
		[ "$d" = . ] && return 0
		dir_of "$d"
		d=$_d
	done
}

# owner_of sets owner_kind (pkg, mod or none) and owner_dir: the owning directory of a changed file.
owner_of() { # $1 path, $2 go|other
	local d
	dir_of "$1"
	d=$_d
	while :; do
		if [ "$2" = other ] && has "$gomod_dirs" "$d"; then owner_kind=mod; owner_dir=$d; break; fi
		if ! ignored "$d" && has "$go_dirs" "$d"; then owner_kind=pkg; owner_dir=$d; break; fi
		if has "$gomod_dirs" "$d"; then owner_kind=mod; owner_dir=$d; break; fi
		if [ "$d" = . ]; then owner_kind=none; owner_dir=; return 0; fi
		dir_of "$d"
		d=$_d
	done
	if [ -z "$(module_of "$owner_dir")" ]; then owner_kind=none; owner_dir=; fi
	return 0
}

# ---------------------------------------------------------------------------------------------------
# The graph helper: P (packages), E (embedded files), R (reached), G (gone) lines per module.

graph_bin=''
build_graph() {
	[ -n "$graph_bin" ] && return 0
	local status=0
	go -C "$here/graph" build -o "$work/graph" . 2>"$work/graph.err" || status=$?
	if [ "$status" -ne 0 ]; then
		everything "rule 2: the selector could not be built (go build exited $status)"
		return 1
	fi
	graph_bin=$work/graph
}

# graph_read runs the helper on every module into $work/graph.<n>; $@ are repo-relative package dirs.
# Returns 1, with rule 2 recorded, when it fails.
graph_read() {
	local i=0 m status rel d args
	: >"$work/graph.all"
	build_graph || return 1
	for m in $modules; do
		i=$((i + 1))
		args=''
		for d in "$@"; do
			[ "$(module_of "$d")" = "$m" ] || continue
			if [ "$m" = . ]; then rel=$d; elif [ "$d" = "$m" ]; then rel=.; else rel=${d#"$m"/}; fi
			args="$args$rel$nl"
		done
		status=0
		# shellcheck disable=SC2086 # $args is split on newlines (IFS) on purpose
		"$graph_bin" "$m" $args >"$work/graph.$i" 2>"$work/graph.err" || status=$?
		if [ "$status" -ne 0 ]; then
			everything "rule 2: the selector exited $status ($m)"
			return 1
		fi
		# Repository-relative paths.
		while IFS="$tab" read -r kind a b; do
			if [ "$m" != . ]; then
				[ "$a" = . ] && a=$m || a=$m/$a
				[ -n "${b:-}" ] && [ "$kind" = E ] && b=$m/$b
			fi
			printf '%s\t%s\t%s\n' "$kind" "$a" "${b:-}" >>"$work/graph.all"
		done <"$work/graph.$i"
	done
}

# ---------------------------------------------------------------------------------------------------
# Sorting: each changed file into the first kind it matches (docs/selection.md, "How each changed file
# is sorted"). One tree-wide or unplaceable file runs everything.

embeds=''        # "<file><tab><pkg dir>" lines, at the head (and the base when a file was deleted)
if [ -z "$full_reasons" ] && $go_repo && [ "$grain" != paths ]; then
	if graph_read; then
		while IFS="$tab" read -r kind a b; do
			[ "$kind" = E ] && embeds="$embeds$b$tab$a$nl"
		done <"$work/graph.all"
		cp "$work/graph.all" "$work/graph.head"
	fi
fi

# extract_base writes the base commit's tree to $work/base, once. Returns 1 when it cannot.
base_state=''
extract_base() {
	[ "$base_state" = ok ] && return 0
	[ "$base_state" = failed ] && return 1
	local status=0
	mkdir -p "$work/base"
	git archive -o "$work/base.tar" "$base" || status=$?
	[ "$status" -eq 0 ] && { tar -xf "$work/base.tar" -C "$work/base" || status=$?; }
	if [ "$status" -ne 0 ]; then base_state=failed; return 1; fi
	base_state=ok
}

# A non-Go file deleted at the head may have been embedded at the base: read the base's embeds too.
base_embeds_read=false
base_embeds() {
	$base_embeds_read && return 0
	base_embeds_read=true
	local status=0 m
	if ! extract_base; then
		everything "rule 2: the base commit could not be read for its embedded files"
		return 0
	fi
	build_graph || return 0
	for m in $modules; do
		[ -f "$work/base/$m/go.mod" ] || continue
		status=0
		"$graph_bin" "$work/base/$m" >"$work/graph.base" 2>"$work/graph.err" || status=$?
		if [ "$status" -ne 0 ]; then
			everything "rule 2: the selector exited $status ($m, at the base)"
			return 0
		fi
		while IFS="$tab" read -r kind a b; do
			[ "$kind" = E ] || continue
			if [ "$m" != . ]; then [ "$a" = . ] && a=$m || a=$m/$a; b=$m/$b; fi
			embeds="$embeds$b$tab$a$nl"
		done <"$work/graph.base"
	done
}

embedded_by() { # prints the package dir that embeds $1, if any
	local line
	for line in $embeds; do
		case $line in "$1$tab"*) printf '%s' "${line#*"$tab"}"; return 0 ;; esac
	done
}

changed_pkgs=''     # package dirs changed (rows 2, 3, 8)
changed_mods=''     # modules changed as a whole (row 8 at a module root)
code_changed=false  # Go code changed (for a selector of the repository's own)
api_go=''           # non-test .go files
deps_files=''
docs_files=''
only_non_code=true
paths_files=''      # files the paths grain maps to domains
check_hits=''       # "<check><tab><file>" lines
owners=''           # "<file><tab><owner>" for files placed by their owning directory
deleted=${deleted:-}

place_pkg() { # $1 file, $2 go|other; records the owner or runs everything (rule 3)
	owner_of "$1" "$2"
	case $owner_kind in
	pkg) has "$changed_pkgs" "$owner_dir" || changed_pkgs="$changed_pkgs$owner_dir$nl" ;;
	mod) has "$changed_mods" "$owner_dir" || changed_mods="$changed_mods$owner_dir$nl" ;;
	*) esc "$1"; everything "rule 3: no rule places $_e"; return 0 ;;
	esac
	[ "$2" = other ] && owners="$owners$1$tab$owner_dir$nl"
	return 0
}

# also_pkg: a file a caller's own glob placed in rows 4 to 7 still counts for its package, if it has
# one. A file with no owning directory stays where its row put it.
also_pkg() {
	matches "$1" "$caller_re" || return 0
	owner_of "$1" other
	case $owner_kind in
	pkg) has "$changed_pkgs" "$owner_dir" || changed_pkgs="$changed_pkgs$owner_dir$nl" ;;
	mod) has "$changed_mods" "$owner_dir" || changed_mods="$changed_mods$owner_dir$nl" ;;
	*) return 0 ;;
	esac
	owners="$owners$1$tab$owner_dir$nl"
	only_non_code=false
	code_changed=true
}

if [ -z "$full_reasons" ]; then
	while IFS= read -r -d '' f; do
		changed_count=$((changed_count + 1))
		esc "$f"
		fe=$_e
		[ "$changed_count" -le 50 ] && changed_shown="$changed_shown $fe"
		# A path holding a newline or another control character: everything (rule 3), printed escaped.
		case $f in *[[:cntrl:]]*) everything "rule 3: the path $_e holds a control character" ;; esac
		[ -n "$full_reasons" ] && continue # everything is decided; keep counting for the reason line

		# Every whole-tree check whose glob matches is switched on, whatever row places the file.
		placed_by_check=false
		for line in $check_res; do
			if matches "$f" "${line#*"$tab"}"; then
				check_hits="$check_hits${line%%"$tab"*}$tab$fe$nl"
				case $line in extra-check:*) ;; *) placed_by_check=true ;; esac
			fi
		done

		# 1. Tree-wide.
		if matches "$f" "$tree_wide_re"; then
			only_non_code=false
			if [ "$f" = "$domains_file" ]; then everything "rule 7: the domains file changed ($fe)"
			elif [ "$f" = "$race_file" ]; then everything "rule 7: the race file changed ($fe)"
			else everything "tree-wide: $fe"; fi
			matches "$f" "$deps_re" && deps_files="$deps_files $fe"
			continue
		fi
		if [ "$grain" = paths ]; then
			# No graph: anything not tree-wide, a check input, deps, docs or non-code maps to a domain.
			if $placed_by_check; then only_non_code=false
			elif matches "$f" "$deps_re"; then only_non_code=false; deps_files="$deps_files $fe"
			elif matches "$f" "$docs_re"; then only_non_code=false; docs_files="$docs_files $fe"
			elif matches "$f" "$non_code_re"; then :
			else only_non_code=false; paths_files="$paths_files$f$nl"; fi
			continue
		fi
		# 2. Go code, wherever it is.
		case $f in
		*.go)
			only_non_code=false
			code_changed=true
			case $f in *_test.go) ;; *) api_go="$api_go $fe" ;; esac
			place_pkg "$f" go
			continue
			;;
		esac
		# 3. Package data: under testdata/, or embedded (at the head, or at the base when deleted).
		case /$f in
		*/testdata/*) only_non_code=false; code_changed=true; place_pkg "$f" other; continue ;;
		esac
		has "$deleted" "$f" && base_embeds
		emb=$(embedded_by "$f")
		if [ -n "$emb" ]; then
			only_non_code=false
			code_changed=true
			has "$changed_pkgs" "$emb" || changed_pkgs="$changed_pkgs$emb$nl"
			continue
		fi
		# 4. A whole-tree check's input.
		if $placed_by_check; then only_non_code=false; also_pkg "$f"; continue; fi
		# 5. Dependencies.
		if matches "$f" "$deps_re"; then only_non_code=false; deps_files="$deps_files $fe"; also_pkg "$f"; continue; fi
		# 6. Documents.
		if matches "$f" "$docs_re"; then only_non_code=false; docs_files="$docs_files $fe"; also_pkg "$f"; continue; fi
		# 7. Non-code.
		if matches "$f" "$non_code_re"; then also_pkg "$f"; continue; fi
		# 8. Another file in a package or module; 9. anything else (rule 3).
		only_non_code=false
		code_changed=true
		place_pkg "$f" other
	done <"$work/changed"
fi

# ---------------------------------------------------------------------------------------------------
# From files to packages.

reached=''          # reached package dirs, repo-relative
all_pkgs=''
if [ -z "$full_reasons" ] && [ "$grain" != paths ] && [ -f "$work/graph.head" ]; then
	while IFS="$tab" read -r kind a _; do
		[ "$kind" = P ] && all_pkgs="$all_pkgs$a$nl"
	done <"$work/graph.head"
fi

if [ -z "$full_reasons" ] && [ "$grain" != paths ] && { [ -n "$changed_pkgs" ] || [ -n "$changed_mods" ]; }; then
	if [ "$grain" = module ]; then
		reached=$all_pkgs
	elif [ -n "$select_command" ]; then
		# The command is the base commit's (rule 7): it runs in a copy of the base, and reads the head
		# through CI_HEAD_DIR. Its answer can only add to the packages the pull request changes.
		status=0
		if ! extract_base; then
			everything "rule 2: the base commit could not be read to run the selector"
		elif [ ! -f "$work/graph.head" ]; then
			everything "rule 2: the head's packages could not be read"
		else
			head_dir=$(pwd)
			(
				cd "$work/base"
				export CI_HEAD_DIR="$head_dir" CI_BASE="$base" CI_HEAD="$head" CI_CHANGED="$work/changed"
				bash -c "$select_command"
			) >"$work/selected" 2>"$work/selected.err" || status=$?
			if [ "$status" -ne 0 ]; then
				everything "rule 2: the selector exited $status"
			else
				n=0
				selected=''
				while IFS= read -r ip || [ -n "$ip" ]; do
					n=$((n + 1))
					[ -z "$ip" ] && continue
					d=''
					while IFS="$tab" read -r kind a b; do
						[ "$kind" = P ] && [ "$b" = "$ip" ] && { d=$a; break; }
					done <"$work/graph.head"
					if [ -z "$d" ]; then everything "rule 2: the selector printed a path outside the modules (line $n)"; break; fi
					has "$selected" "$d" || selected="$selected$d$nl"
				done <"$work/selected"
				[ -z "$selected" ] && $code_changed && [ -z "$full_reasons" ] && everything "rule 2: the selector printed no package"
				reached=$selected
				for d in $changed_pkgs; do has "$reached" "$d" || reached="$reached$d$nl"; done
				for m in $changed_mods; do
					for d in $all_pkgs; do
						[ "$(module_of "$d")" = "$m" ] && { has "$reached" "$d" || reached="$reached$d$nl"; }
					done
				done
			fi
		fi
	else
		# Every package of a module changed as a whole, plus the changed packages and their importers.
		for m in $changed_mods; do
			for d in $all_pkgs; do
				[ "$(module_of "$d")" = "$m" ] && { has "$reached" "$d" || reached="$reached$d$nl"; }
			done
		done
		# shellcheck disable=SC2086 # split on newlines (IFS) on purpose
		if [ -n "$changed_pkgs" ] && graph_read $changed_pkgs; then
			while IFS="$tab" read -r kind a _; do
				case $kind in
				R) has "$reached" "$a" || reached="$reached$a$nl" ;;
				G) everything "rule 3: ./$a is gone from the head, so its importers cannot be read" ;;
				esac
			done <"$work/graph.all"
		fi
	fi
fi

# Documents: the packages named as reading them.
docs_tests=''
for d in $(list_from "${INPUT_DOCS_TESTS:-}"); do docs_tests="$docs_tests$(clean_path "$d")$nl"; done
docs_reached=''
if [ -z "$full_reasons" ] && [ -n "$docs_files" ]; then
	for d in $docs_tests; do has "$reached" "$d" || docs_reached="$docs_reached$d$nl"; done
fi

# ---------------------------------------------------------------------------------------------------
# Domains.

domain_of() { # prints the domain holding package dir $1, or nothing (longest path wins)
	local line dname dpath p0 score best=-1 found=''
	for line in $domains_lines; do
		dname=${line%% *}
		dpath=${line#* }
		score=-1
		case $dpath in
		...) score=0 ;;
		*/...)
			p0=${dpath%/...}
			if [ "$1" = "$p0" ]; then score=$((2 * ${#p0})); else case $1 in "$p0"/*) score=$((2 * ${#p0})) ;; esac; fi
			;;
		*) [ "$1" = "$dpath" ] && score=$((2 * ${#dpath} + 1)) ;;
		esac
		if [ "$score" -gt "$best" ]; then best=$score; found=$dname; fi
	done
	printf '%s' "$found"
}

unit_domains=''     # domains with a reached package, in the file's order
pkgs_in=''          # "<domain><tab><pkg>" lines
place_domains() { # $1: set of package dirs
	local d dom
	for d in $1; do
		dom=$(domain_of "$d")
		if [ -z "$dom" ]; then everything "rule 3: no domain holds ./$d"; continue; fi
		pkgs_in="$pkgs_in$dom$tab$d$nl"
	done
}
if [ -z "$full_reasons" ]; then
	if [ "$grain" = paths ]; then
		for f in $paths_files; do
			hit=false
			for line in $domains_lines; do
				if matches "$f" "$(list_re "${line#* }")"; then
					pkgs_in="$pkgs_in${line%% *}$tab$nl"
					hit=true
				fi
			done
			esc "$f"
			$hit || everything "rule 3: no rule places $_e"
		done
	else
		place_domains "$reached"
		place_domains "$docs_reached"
	fi
fi
for dom in $domain_names; do
	for line in $pkgs_in; do
		case $line in "$dom$tab"*) has "$unit_domains" "$dom" || unit_domains="$unit_domains$dom$nl" ;; esac
	done
done

# ---------------------------------------------------------------------------------------------------
# The decision.

full=false
[ -n "$full_reasons" ] && full=true

check_on() { # is whole-tree check $1 on?
	$full && return 0
	local line
	for line in $check_hits; do case $line in "$1$tab"*) return 0 ;; esac; done
	return 1
}

pkgs=''
if ! $full; then
	for line in $pkgs_in; do
		d=${line#*"$tab"}
		[ -z "$d" ] && continue
		case " $pkgs " in *" ./$d "*) ;; *) pkgs="${pkgs:+$pkgs }./$d" ;; esac
	done
	[ "$pkgs" = './.' ] && pkgs='.'
fi

code_reached=false
{ [ -n "$reached" ] || { [ "$grain" = paths ] && [ -n "$unit_domains" ]; }; } && code_reached=true

# decide sets the job switches, the domains and race from $full and the reached packages. It runs
# again when the OS scan finds a rule 5, so a late "everything" is everything for every output.
decide() {
	if $full; then
		test=true; static=true; docs=true; deps=true; api=true; skip=false
		domains=$domain_names
	else
		test=false; [ -n "$unit_domains" ] && test=true
		static=$test
		check_on lint && static=true
		docs=false; [ -n "$docs_files" ] && docs=true
		deps=false; [ -n "$deps_files" ] && deps=true
		api=false; { [ -n "$api_go" ] || check_on api; } && api=true
		skip=false; $only_non_code && skip=true
		domains=$unit_domains
		check_on lint && ! $test && domains=$domain_names
	fi

	# Race: the domains holding a reached package on the race list (or any reached package without one).
	race_domains=''
	for dom in $domain_names; do
		if $full; then
			if ! $have_race || has "$labels" ci:race-all; then race_domains="$race_domains$dom$nl"; continue; fi
			for p in $race_list; do [ "$(domain_of "$p")" = "$dom" ] && { race_domains="$race_domains$dom$nl"; break; }; done
			continue
		fi
		has "$unit_domains" "$dom" || continue
		if ! $have_race || has "$labels" ci:race-all; then race_domains="$race_domains$dom$nl"; continue; fi
		for line in $pkgs_in; do
			case $line in "$dom$tab"*) has "$race_list" "${line#*"$tab"}" && { race_domains="$race_domains$dom$nl"; break; } ;; esac
		done
	done
}
decide

# OS-specific files in the reached packages: a file-name suffix, or a //go:build line naming a system.
goos='aix|android|darwin|dragonfly|freebsd|hurd|illumos|ios|js|linux|nacl|netbsd|openbsd|plan9|solaris|wasip1|windows|zos|unix'
os_files=''
darwin_files=''
scan_os() {
	local f status
	while IFS= read -r -d '' f; do
		case $f in *.go) ;; *) continue ;; esac
		dir_of "$f"
		has "$reached" "$_d" || continue
		esc "$f"
		fe=$_e
		{
			if [[ $f =~ _($goos)(_[a-z0-9]+)?(_test)?\.go$ ]]; then
				os_files="$os_files $fe"
				[[ $f =~ _(darwin|unix|ios)(_[a-z0-9]+)?(_test)?\.go$ ]] && darwin_files="$darwin_files $fe"
				continue
			fi
			status=0
			grep -q -E "^//go:build .*\\b($goos)\\b" "$f" || status=$?
			case $status in
			0)
				os_files="$os_files $fe"
				status=0
				grep -q -E '^//go:build .*\b(darwin|unix|ios)\b' "$f" || status=$?
				case $status in 0) darwin_files="$darwin_files $fe" ;; 1) ;; *) everything "rule 5: grep exited $status while reading $fe"; return 0 ;; esac
				;;
			1) ;;
			*) everything "rule 5: grep exited $status while reading $fe"; return 0 ;;
			esac
		}
	done <"$head_files_file"
}
if ! $full && $code_reached && [ "$grain" != paths ] && { [ "$macos" = auto ] || [ -n "$build_targets" ]; }; then
	scan_os
	if [ -n "$full_reasons" ]; then
		# A rule 5 found while scanning: everything, after all.
		full=true
		pkgs=''
		decide
	fi
fi

os_list=''
if $full || $code_reached; then
	os_list=$os_pr
	add_mac=false
	case $macos in
	always) add_mac=true ;;
	auto) { $full || [ -n "$darwin_files" ]; } && add_mac=true ;;
	label) has "$labels" ci:os && add_mac=true ;;
	esac
	$add_mac && ! has "$os_list$nl" macos-latest && os_list="$os_list${os_list:+$nl}macos-latest"
	# ci:os adds the os-label runners, over the same packages: it only widens.
	if has "$labels" ci:os; then
		for o in $os_label; do has "$os_list$nl" "$o" || os_list="$os_list${os_list:+$nl}$o"; done
	fi
fi

targets=''
if [ -n "$build_targets" ] && { $full || [ -n "$os_files" ]; }; then targets=$build_targets; fi

# live, golden, e2e: a changed file matches one of the globs, or a reached package is in a named domain.
paths_job() { # $1 the setting's value -> true/false/off
	local entries e
	entries=$(list_from "$1")
	[ -z "$entries" ] && { printf off; return 0; }
	$full && { printf true; return 0; }
	for e in $entries; do
		if has "$domain_names" "$e"; then has "$unit_domains" "$e" && { printf true; return 0; }
		else
			while IFS= read -r -d '' f; do matches "$f" "$(list_re "$e")" && { printf true; return 0; }; done <"$work/changed"
		fi
	done
	printf false
}
live=$(paths_job "${INPUT_LIVE_PATHS:-}")
golden=$(paths_job "${INPUT_GOLDEN_PATHS:-}")
e2e=$(paths_job "${INPUT_E2E_PATHS:-}")

# ---------------------------------------------------------------------------------------------------
# The outputs, and the reason.

to_json() { # newline set -> compact JSON list
	local s=$1
	if [ -z "$s" ]; then printf '[]'; return 0; fi
	jq -R -s -c 'split("\n") | map(select(length > 0))' <<<"$s"
}

checks_json='{'
sep=''
for cname in $check_names; do
	v=false; check_on "$cname" && v=true
	checks_json="$checks_json$sep\"$cname\": $v"
	sep=', '
done
checks_json="$checks_json}"

reason=''
say() { reason="$reason$1$nl"; }

if $full; then
	r=''
	for line in $full_reasons; do r="${r:+$r; }$line"; done
	say "changes: everything runs: $r"
else
	shown=${changed_shown# }
	[ "$changed_count" -gt 50 ] && shown="$shown … and $((changed_count - 50)) more"
	say "changed: $shown"
fi
for pair in $label_implies; do
	has "$labels_given" "${pair% *}" && has "$label_added" "${pair#* }" && say "label ${pair% *}: also gives ${pair#* }"
done
has "$labels" ci:full && say "label ci:full: everything runs"
if has "$labels" ci:os; then
	os_label_shown=""
	for o in $os_label; do os_label_shown="$os_label_shown${os_label_shown:+ }$o"; done
	say "label ci:os: adds ${os_label_shown:-nothing (os-label is empty)}, over the same packages"
fi
has "$labels" ci:race-all && say "label ci:race-all: race on every domain with a reached package"

for dom in $domain_names; do
	if $full; then say "unit $dom, static $dom: runs, for everything"; continue; fi
	dp=''
	for line in $pkgs_in; do
		case $line in "$dom$tab"*) d=${line#*"$tab"}; [ -n "$d" ] && dp="$dp ./$d" ;; esac
	done
	if [ -n "$dp" ]; then
		if [ "$grain" = paths ]; then say "unit $dom, static $dom: runs"; else say "unit $dom, static $dom: runs, for${dp}"; fi
	elif check_on lint; then
		lint_files=''
		for line in $check_hits; do case $line in "lint$tab"*) lint_files="$lint_files ${line#*"$tab"}" ;; esac; done
		say "unit $dom: left out, static $dom: runs, for everything (lint:$lint_files)"
	else
		say "unit $dom, static $dom: left out"
	fi
done
for dom in $domain_names; do
	if has "$race_domains" "$dom"; then
		if $have_race && ! has "$labels" ci:race-all; then say "race $dom: runs, for its packages in $race_file"
		elif $full; then say "race $dom: runs, for everything"
		else
			dp=''
			for line in $pkgs_in; do case $line in "$dom$tab"*) dp="$dp ./${line#*"$tab"}" ;; esac; done
			say "race $dom: runs, for${dp}"
		fi
	else
		say "race $dom: left out"
	fi
done
if [ -n "$os_list" ]; then
	osl=''
	for o in $os_list; do osl="${osl:+$osl }$o"; done
	say "os: runs on $osl, for the same packages"
else
	say "os: left out: no code reached"
fi
if [ -n "$build_targets" ]; then
	if [ -n "$targets" ]; then
		if $full; then say "vet and build: runs, for everything"; else say "vet and build: runs, for${os_files}"; fi
	else
		say "vet and build: left out"
	fi
fi
job_line() { # $1 name, $2 on, $3 files
	if [ "$2" = true ]; then
		if $full; then say "$1: runs, for everything"; else say "$1: runs, for${3:- the packages above}"; fi
	else
		say "$1: left out"
	fi
}
api_files=$api_go
for line in $check_hits; do case $line in "api$tab"*) api_files="$api_files ${line#*"$tab"}" ;; esac; done
job_line api "$api" "$api_files"
docs_why=$docs_files
[ -n "$docs_reached" ] && for d in $docs_reached; do docs_why="$docs_why ./$d"; done
job_line docs "$docs" "$docs_why"
job_line deps "$deps" "$deps_files"
switched=''
for cname in $check_names; do
	case $cname in lint | api) continue ;; esac
	if check_on "$cname"; then
		cf=''
		for line in $check_hits; do case $line in "$cname$tab"*) cf="$cf ${line#*"$tab"}" ;; esac; done
		if $full; then say "check $cname: runs, over the whole tree"; else say "check $cname: runs, over the whole tree, for$cf"; fi
	else
		say "check $cname: left out"
	fi
done
for cname in $check_names; do check_on "$cname" && switched="${switched:+$switched,}$cname"; done
[ "$live" != off ] && job_line live "$live" ""
[ "$golden" != off ] && job_line golden "$golden" ""
[ "$e2e" != off ] && job_line e2e "$e2e" ""
say "changes: skip=$skip full=$full test=$test static=$static docs=$docs deps=$deps api=$api checks=${switched:-none}"

[ "$live" = off ] && live=false
[ "$golden" = off ] && golden=false
[ "$e2e" = off ] && e2e=false

# domain-pkgs: each domain's reached packages, the packages its unit, os-leg, race and static jobs run
# over. Empty on a whole-tree run, and for a domain the paths grain places (its lines are globs, not
# packages): such a job runs every package of its domain.
domain_pkgs='{}'
if ! $full && [ "$grain" != paths ]; then
	domain_pkgs=$(printf '%s' "$pkgs_in" | jq -R -s -c '
		split("\n") | map(select(length > 0) | split("\t") | select((.[1] // "") != ""))
		| group_by(.[0])
		| map({key: .[0][0], value: (map(if .[1] == "." then "." else "./" + .[1] end) | unique | join(" "))})
		| from_entries')
fi

# domain-parts: {domain: N} for each domain split into N > 1 parts, from the base commit's file.
domain_parts_json=$(printf '%s' "$domain_parts" | jq -R -s -c '
	split("\n") | map(select(length > 0) | split(" ") | {key: .[0], value: (.[1] | tonumber)})
	| map(select(.value > 1)) | from_entries')

delim="EOF_$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
{
	printf 'skip=%s\nfull=%s\ntest=%s\nstatic=%s\ndocs=%s\ndeps=%s\napi=%s\n' "$skip" "$full" "$test" "$static" "$docs" "$deps" "$api"
	printf 'checks=%s\n' "$checks_json"
	printf 'pkgs=%s\n' "$pkgs"
	printf 'domain-pkgs=%s\n' "$domain_pkgs"
	printf 'domains=%s\n' "$(to_json "$domains")"
	printf 'domain-parts=%s\n' "$domain_parts_json"
	printf 'race-parts=%s\n' "$(to_json "$race_domains")"
	printf 'os=%s\n' "$(to_json "$os_list")"
	printf 'targets=%s\n' "$(to_json "$targets")"
	printf 'live=%s\ngolden=%s\ne2e=%s\n' "$live" "$golden" "$e2e"
	printf 'reason<<%s\n%s%s\n' "$delim" "$reason" "$delim"
} >>"$out_file"
printf '%s' "$reason"
{
	# shellcheck disable=SC2016 # backticks for Markdown, not a command
	printf '### changes\n\n```\n%s```\n' "$reason"
} >>"$summary_file"
