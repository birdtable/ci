#!/usr/bin/env bash
# content/secrets.sh: content.yml's secrets job. Run from the root of a full clone of the repository
# it scans, checked out at the commit under test:
#
#   bash content/secrets.sh <hatch> <gitleaks> <gitleaks-base.toml>
#
# The third is the file content/tools.sh writes beside the tools it fetches: gitleaks's own rules
# less every allowance by path, with one of ours: a whole Go checksum line in a Go checksum file is no
# generic-api-key (gosum-allowance.toml).
#
# It reads the event from env: EVENT (pull_request or push), and BASE and HEAD for a pull request,
# BEFORE and SHA for a push; and SECRETS_CONFIG, the rules file, a slash path below the repository's
# top (.gitleaks.toml when unset), as hatch leak's --secrets-config names one. hatch secrets runs the
# pinned gitleaks over the commits the run brings: a pull request's, from its base to its head, or a
# push's, from the commit the branch was at to the one pushed (the pushed commit alone when no earlier
# one is named). The rules are the rules file of the base a pull request goes into, or of the pushed
# commit, so a pull request cannot loosen its own scan; with no .gitleaks.toml there, gitleaks's own
# rules less their allowances by path, with that one of ours (the third argument), which a rules file's useDefault takes too.
# A rules file named other than .gitleaks.toml must be there. hatch is red unless gitleaks scanned
# what git says the range adds and the text of each of its commits (message, author, every header), reads
# gitleaks:allow as any line, and refuses a .gitleaksignore and any path holding gitleaks.toml in what it
# scans, but a root .gitleaks.toml, which this script refuses when the rules are another file's. This script
# refuses a range whose commits change the rules file, the root one too, but for one: a range that changes that file and nothing else, where a reviewer
# reads it (RULES_ALONE=reviewed, which content.yml and go-lib/leaks.sh set, and tag-push does not).
# That range is scanned by the rules it replaces, a push by those at BEFORE, and can be green. The first
# root .gitleaks.toml of a repository comes in the same way: there is none to replace, so the range that adds
# it is scanned by gitleaks's own rules less their allowances by path, never by the file it adds. The job
# then says in a warning, and in its summary with the file's diff, that the rules change and need a
# reviewer's verdict: this script does not hold such a change, only review does.
# TAG_OBJECT, when set, is the full id of an annotated tag, whose stored text is scanned too, by the same
# rules, with that of each tag it names in turn; the range may then be empty. tag-push alone sets it.
set -euo pipefail

refuse() {
	echo "::error title=secrets::$1"
	exit 1
}

[ "$#" -eq 3 ] || refuse "usage: secrets.sh <hatch> <gitleaks> <gitleaks-base.toml>"
hatch=$1 gitleaks=$2 defaults_src=$3
sha_re='^[0-9a-f]{40}$'
zero=0000000000000000000000000000000000000000

# The rules file is a slash path below the top, as hatch leak's --secrets-config is: no leading /, no
# empty, . or .. part, no trailing /, and only letters, digits, '.', '_', '-' and '/', so no pathspec
# magic, glob or revision syntax reaches git. A name holding gitleaks.toml, other than the root
# .gitleaks.toml, is refused as hatch refuses it.
# CONFIG_SETTING names the setting in a refusal: make-lib calls it leaks-config, as its text names no secret.
setting=${CONFIG_SETTING:-secrets-config}
[[ $setting =~ ^[a-z-]+$ ]] || refuse "CONFIG_SETTING '$setting' is not a setting name"
config=${SECRETS_CONFIG-.gitleaks.toml}
[ -n "$config" ] || refuse "$setting is empty: leave it out for .gitleaks.toml, or name the rules file"
[[ $config =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "$setting '$config' holds a character other than letters, digits, '.', '_', '-' and '/'"
case "/$config/" in
*//* | */./* | */../*) refuse "$setting '$config' is not a slash path below the repository's top: no leading or trailing /, and no empty, . or .. part" ;;
esac
lower=$(printf '%s' "$config" | tr '[:upper:]' '[:lower:]')
if [ "$config" != .gitleaks.toml ] && [[ $lower == *gitleaks.toml* ]]; then
	refuse "$setting '$config' holds gitleaks.toml, which gitleaks's own allow-list skips unread: name it another way"
fi

case ${EVENT:-} in
pull_request)
	[[ ${BASE:-} =~ $sha_re ]] || refuse "the pull request's base is not a full commit sha"
	[[ ${HEAD:-} =~ $sha_re ]] || refuse "the pull request's head is not a full commit sha"
	range="$BASE..$HEAD"
	rules_at=$BASE
	;;
push)
	[[ ${SHA:-} =~ $sha_re ]] || refuse "the pushed commit is not a full commit sha"
	if [[ ${BEFORE:-} =~ $sha_re ]] && [ "$BEFORE" != "$zero" ]; then
		range="$BEFORE..$SHA"
	else
		range="$SHA^..$SHA"
	fi
	rules_at=$SHA
	;;
*) refuse "secrets runs on pull_request and push, and this run is '${EVENT:-}'" ;;
esac

# Each end must be in the clone: a range git cannot read is red here, by name, not inside hatch.
from=${range%%..*} to=${range#*..}
for c in "${from%^}" "$to"; do
	git cat-file -e "$c^{commit}" 2>/dev/null || refuse "$c is not a commit in the clone"
done

# paths <pathspec...>: each path the range changes: one that a commit changes, a merge's being those that
# differ from every parent's, so that merging in a main that changed a file changes nothing here; and one
# that differs between the two ends, from where they parted, so that a merge which takes a file back to
# an older copy is seen. No path is left out by a merge that drops a side (--full-history), or by
# .gitmodules (--ignore-submodules=none).
bases=()
while IFS= read -r c; do bases+=("$c"); done < <(git merge-base --all "$from" "$to")
[ "${#bases[@]}" -gt 0 ] || bases=("$from")
paths() {
	local b
	git log --diff-merges=combined --full-history --no-renames --ignore-submodules=none --format= --name-only "$range" -- "$@" || return 1
	for b in "${bases[@]}"; do
		git diff --no-renames --ignore-submodules=none --name-only "$b" "$to" -- "$@" || return 1
	done
}

# A range that adds, changes, deletes or renames the rules file, or turns it or a folder above it into a
# link, is red, but for one that changes that file and nothing else, for a reviewer to read. It is
# scanned by the rules it replaces, and leaves a regular file at each commit. A range that adds the first
# root .gitleaks.toml is held to the same, from its first commit on.
rules_change=
changed=$(paths ":(literal)$config") || refuse "the commits of $range cannot be listed"
if [ -n "$changed" ]; then
	why="the commits of $range change the rules file $config, which is read at the base alone"
	how="change it in a pull request that changes no other file in any of its commits, for a reviewer to read"
	[ "${RULES_ALONE:-}" = reviewed ] || refuse "$why, and no reviewer reads this range: $how"
	others=$(paths . ":(exclude,literal)$config") || refuse "the commits of $range cannot be listed"
	if [ -n "$others" ]; then
		echo "changed beside the rules file: ${others%%$'\n'*}"
		refuse "$why, and another file beside it, named above: $how"
	fi
	[ "${#bases[@]}" -eq 1 ] || refuse "$why, and its two ends have more than one merge base: cut the branch from the base again"
	# The new rules are read as the branch holds them. That is what lands only where the base's own copy is
	# the one the branch left it with: two changes, each fine alone, could merge into rules nothing here read.
	was=$(git ls-tree "${bases[0]}" -- "$config") || refuse "the tree of ${bases[0]} cannot be read"
	now=$(git ls-tree "$from" -- "$config") || refuse "the tree of $from cannot be read"
	[ "$EVENT" = push ] || [ "$was" = "$now" ] ||
		refuse "$why, and the base changed it too since this branch left it, so the rules read here are not those that would land: merge the base in"
	if [ "$EVENT" = push ]; then
		[ "$from" = "${BEFORE:-}" ] || refuse "$why, and the push names no earlier commit, whose rules would scan it"
		[ "${bases[0]}" = "$from" ] || refuse "$why, and the push does not follow $from, whose rules would scan it"
		rules_at=$from
	fi
	commits=$(git rev-list "$range") || refuse "the commits of $range cannot be listed"
	while IFS= read -r c; do
		left=$(git ls-tree "$c" -- "$config") || refuse "the tree of $c cannot be read"
		case $left in
		"100644 blob "* | "100755 blob "*) ;;
		*) refuse "$why, and $c does not hold it as a regular file: each commit holds it, added or changed in place, never deleted, renamed or made a link" ;;
		esac
	done <<<"$commits"
	rules_change=1
fi

# A root .gitleaks.toml that is not the rules here is still what other scans read by its name, and hatch lets
# one by when --config names the rules: a range that adds or changes one is red, and one that only deletes
# it is not. A merge counts when its copy differs from every parent's.
if [ "$config" != .gitleaks.toml ]; then
	listed=$(git log --diff-merges=combined --full-history --no-renames --format='commit %H' --name-only "$range" -- ':(literal).gitleaks.toml') ||
		refuse "the commits of $range cannot be listed"
	while read -r word c; do
		case $word in
		commit) at=$c && continue ;;
		"") continue ;;
		esac
		left=$(git ls-tree "$at" -- .gitleaks.toml) || refuse "the tree of $at cannot be read"
		[ -z "$left" ] || refuse "$at adds or changes a root .gitleaks.toml, and the rules here are $config: take it out of the range"
	done <<<"$listed"
fi

# The tag's own text is read by its object id, never by a name that a branch could share.
if [ -n "${TAG_OBJECT:-}" ]; then
	[[ $TAG_OBJECT =~ $sha_re ]] || refuse "the tag's object is not a full id"
	[ "$(git cat-file -t "$TAG_OBJECT" 2>/dev/null)" = tag ] || refuse "$TAG_OBJECT is not an annotated tag in the clone"
fi

# The rules file as the base holds it: a regular file, under folders that are folders, never a link,
# so the base's own copy is what is read and no link is followed out of the tree. A folder above it
# that the base holds as a link is red by name; git ls-tree never reads through one.
part=
IFS=/ read -r -a parts <<<"$config"
for p in "${parts[@]:0:${#parts[@]}-1}"; do
	part=${part:+$part/}$p
	mode=$(git ls-tree "$rules_at" -- "$part" | cut -d' ' -f1) || refuse "the tree of $rules_at cannot be read"
	[ -z "$mode" ] || [ "$mode" = 040000 ] || refuse "the rules file $config is under $part, which $rules_at holds as no folder (mode $mode): a link is never followed"
done
# None there is git's own answer, an empty listing from a read that did not fail, and gitleaks's own rules
# then scan: for the root .gitleaks.toml alone, also when the range adds it. A named file must be there.
listing=$(git ls-tree "$rules_at" -- "$config") || refuse "the tree of $rules_at cannot be read"
case $listing in
"100644 blob "* | "100755 blob "*) ;;
"") [ "$config" = .gitleaks.toml ] || refuse "the rules file $config is not at $rules_at: the rules are the base's own, so a rules file the range adds is not read" ;;
*) refuse "the rules file $config is no regular file at $rules_at (mode ${listing%% *}): a link is never followed" ;;
esac

# gitleaks's own rules are gitleaks-base.toml, tools.sh's: gitleaks's default rules with every
# allowance by path taken out, so a secret in an image, a lockfile, vendor/ or node_modules/ is found
# like one anywhere else, and one put in, for a whole Go checksum line in a Go checksum file. Both files gitleaks reads are written outside the tree, where hatch holds
# them and a range cannot change them, and are named .toml, which gitleaks reads an [extend] path by.
[ -f "$defaults_src" ] || refuse "$defaults_src, the rules content/tools.sh writes, is missing"
dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/secrets.XXXXXX")
trap 'rm -rf "$dir"' EXIT
[[ $dir =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "the rules folder $dir holds a character a TOML string would have to escape"
defaults="$dir/defaults.toml"
cp "$defaults_src" "$defaults"

# The base's rules file is the rules, and its `[extend] useDefault = true` is rewritten to an [extend]
# path naming that copy: gitleaks's own rules come in as that copy holds them, and the
# repository's own allowances, by path too, apply as written. What could take the defaults some other
# way is refused, as hatch refuses a rules file in the tree: outside comment lines, any \u, \U or \x
# (an escape can spell a key), the word extend in any letter case but on a line that is exactly
# [extend], and in that table any line but useDefault = true or false. A lone carriage return ends a
# line here, as it does for gitleaks.
# read_rules <commit> <out>: the rules file at <commit>, so rewritten.
read_rules() {
	local bad
	if ! bad=$(git cat-file blob "$1:$config" | tr '\r' '\n' | awk -v defaults="$defaults" -v rules="$2" '
		function no(why) { print "line " NR ": " why; bad = 1; exit 1 }
		{
			text = $0
			sub(/^[ \t]+/, "", text)
			sub(/[ \t]+$/, "", text)
			if (text == "" || text ~ /^#/) { print >rules; next }
			if (text ~ /\\[uUx]/) no("it holds \\u, \\U or \\x outside a comment line, which can spell a key this cannot read: write the character itself")
			if ($0 == "[extend]") { inextend = 1; print >rules; next }
			if (text ~ /^\[/) inextend = 0
			if (inextend) {
				if (text ~ /^useDefault[ \t]*=[ \t]*true$/) { print "path = \"" defaults "\"" >rules; next }
				if (text ~ /^useDefault[ \t]*=[ \t]*false$/) { print >rules; next }
				no("a line of its [extend] table is not useDefault = true or false, so it could take rules this does not hold")
			}
			if (tolower(text) ~ /extend/) no("it holds the word extend outside a comment line, other than a line that is exactly [extend]: reword it")
			print >rules
		}
		END { if (!bad) close(rules) }'); then
		refuse "the rules file $config at $1 is refused, ${bad:-as it could not be read}"
	fi
}
# No file is left unread for its size (--max-target-megabytes 0): hatch names one past its cap and stays green.
args=(secrets --range "$range" --gitleaks "$gitleaks" --max-target-megabytes 0)
[ -z "${TAG_OBJECT:-}" ] || args+=(--tag "$TAG_OBJECT")
if [ -n "$listing" ]; then
	rules="$dir/rules.toml"
	read_rules "$rules_at" "$rules"
	args+=(--config "$rules")
	echo "secrets: $range, with the rules of $config at $rules_at, whose useDefault takes gitleaks's own rules less their allowances by path, with one for a whole Go checksum line"
else
	args+=(--config "$defaults")
	echo "secrets: $range, with gitleaks's own rules less their allowances by path, with one for a whole Go checksum line: there is no .gitleaks.toml at $rules_at"
fi
# New rules this script or gitleaks could not read would leave every later range red, once they are the base's.
[ -z "$rules_change" ] || read_rules "$to" "$dir/next.toml"
"$hatch" "${args[@]}"
[ -n "$rules_change" ] || exit 0

# The scan is green, so the new rules hold no secret the old ones find, and only now is any of them shown.
if ! out=$("$gitleaks" stdin --no-banner --no-color --config "$dir/next.toml" </dev/null 2>&1); then
	LC_ALL=C cat -v <<<"$out" | sed -n 's/\^\[\[[0-9;]*m//g; s/^/gitleaks: /; 1,5p'
	refuse "gitleaks cannot load the rules file $config at $to, so every later range would be red: its error is above"
fi
line="the secrets rules change here, in $config, and this check does not hold them: they need a reviewer's verdict that names the file"
echo "::warning title=secrets rules::$line"
[ -n "${GITHUB_STEP_SUMMARY:-}" ] || exit 0
# The diff as inert text: an indented block, which no line of it can end, with every byte but printable
# ASCII, tab and newline spelled out (cat -v), so nothing in it is hidden or read as Markdown; --text, as
# a .gitattributes could call the file binary. A summary holds 1 MiB, so a longer diff is cut, by name.
git diff --no-color --no-ext-diff --no-textconv --no-renames --text "${bases[0]}" "$to" -- ":(literal)$config" |
	LC_ALL=C cat -v | sed 's/^/    /' >"$dir/diff"
{
	printf '### Secrets rules change\n\nIn this range %s.\n\n' "$line"
	if [ "$(wc -c <"$dir/diff")" -gt 500000 ]; then
		printf '**The diff below is cut at 500000 bytes: read the rest in the pull request.**\n\n'
	fi
	head -c 500000 "$dir/diff"
	printf '\n'
} >>"$GITHUB_STEP_SUMMARY"
