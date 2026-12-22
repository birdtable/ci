#!/usr/bin/env bash
# content/secrets.sh: content.yml's secrets job. Run from the root of a full clone of the repository
# it scans, checked out at the commit under test:
#
#   bash content/secrets.sh <hatch> <gitleaks> <gitleaks-base.toml>
#
# The third is the file content/tools.sh writes beside the tools it fetches: gitleaks's own rules
# less every allowance by path.
#
# It reads the event from env: EVENT (pull_request or push), and BASE and HEAD for a pull request,
# BEFORE and SHA for a push; and SECRETS_CONFIG, the rules file, a slash path below the repository's
# top (.gitleaks.toml when unset), as hatch leak's --secrets-config names one. hatch secrets runs the
# pinned gitleaks over the commits the run brings: a pull request's, from its base to its head, or a
# push's, from the commit the branch was at to the one pushed (the pushed commit alone when no earlier
# one is named). The rules are the rules file of the base a pull request goes into, or of the pushed
# commit, so a pull request cannot loosen its own scan; with no .gitleaks.toml there, gitleaks's own
# rules less their allowances by path (the third argument), which a rules file's useDefault takes too.
# A rules file named other than .gitleaks.toml must be there. hatch is red unless gitleaks scanned
# what git says the range adds and the text of each of its commits (message, author, every header), reads
# gitleaks:allow as any line, and refuses a .gitleaksignore and any path holding gitleaks.toml in what it
# scans, but a root .gitleaks.toml, which this script refuses; this script refuses a range whose commits
# change the named rules file. Either way a range that changes the rules file is red whatever the change, so
# the rules never change in a range scanned.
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

# A range whose commits add, change, delete or rename the rules file, or turn it or a folder above it
# into a link, is red whatever the change: it would be scanned by rules it could not change, and the
# next range by rules it did. Merge commits are read against each parent.
changed=$(git log -m --no-renames --format= --name-only "$range" -- ":(literal)$config") ||
	refuse "the commits of $range cannot be listed"
[ -z "$changed" ] || refuse "the commits of $range change the rules file $config, which is read at the base alone: no such change can land yet, not even in a pull request of its own, so take it out of the range"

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
listing=$(git ls-tree "$rules_at" -- "$config") || refuse "the tree of $rules_at cannot be read"
case $listing in
"100644 blob "* | "100755 blob "*) ;;
"") [ "$config" = .gitleaks.toml ] || refuse "the rules file $config is not at $rules_at: the rules are the base's own, so a rules file the range adds is not read" ;;
*) refuse "the rules file $config is no regular file at $rules_at (mode ${listing%% *}): a link is never followed" ;;
esac

# gitleaks's own rules are gitleaks-base.toml, tools.sh's: gitleaks's default rules with every
# allowance by path taken out, so a secret in an image, a lockfile, vendor/ or node_modules/ is found
# like one anywhere else. Both files gitleaks reads are written outside the tree, where hatch holds
# them and a range cannot change them, and are named .toml, which gitleaks reads an [extend] path by.
[ -f "$defaults_src" ] || refuse "$defaults_src, the rules with no allowance by path, is missing"
dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/secrets.XXXXXX")
trap 'rm -rf "$dir"' EXIT
[[ $dir =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "the rules folder $dir holds a character a TOML string would have to escape"
defaults="$dir/defaults.toml"
cp "$defaults_src" "$defaults"

# The base's rules file is the rules, and its `[extend] useDefault = true` is rewritten to an [extend]
# path naming that copy: gitleaks's own rules come in without their path allowances, and the
# repository's own allowances, by path too, apply as written. What could take the defaults some other
# way is refused, as hatch refuses a rules file in the tree: outside comment lines, any \u, \U or \x
# (an escape can spell a key), the word extend in any letter case but on a line that is exactly
# [extend], and in that table any line but useDefault = true or false. A lone carriage return ends a
# line here, as it does for gitleaks.
# No file is left unread for its size (--max-target-megabytes 0): hatch names one past its cap and stays green.
args=(secrets --range "$range" --gitleaks "$gitleaks" --max-target-megabytes 0)
if [ -n "$listing" ]; then
	rules="$dir/rules.toml"
	if ! why=$(git cat-file blob "$rules_at:$config" | tr '\r' '\n' | awk -v defaults="$defaults" -v rules="$rules" '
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
		refuse "the rules file $config at $rules_at is refused, ${why:-as it could not be read}"
	fi
	args+=(--config "$rules")
	echo "secrets: $range, with the rules of $config at $rules_at, whose useDefault takes gitleaks's own rules less their allowances by path"
else
	args+=(--config "$defaults")
	echo "secrets: $range, with gitleaks's own rules less their allowances by path: there is no .gitleaks.toml at $rules_at"
fi
"$hatch" "${args[@]}"
