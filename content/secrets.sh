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
# BEFORE and SHA for a push. hatch secrets runs the pinned gitleaks over the commits the run brings:
# a pull request's, from its base to its head, or a push's, from the commit the branch was at to the
# one pushed (the pushed commit alone when no earlier one is named). The rules are the
# .gitleaks.toml of the base a pull request goes into, or of the pushed commit, so a pull request
# cannot loosen its own scan; with none there, gitleaks's own rules less their allowances by path
# (the third argument), which a .gitleaks.toml's useDefault takes too. hatch is red unless gitleaks
# scanned what git says the range adds, reads gitleaks:allow as any line, and refuses a
# .gitleaksignore and any path holding gitleaks.toml in what it scans: a range that changes the
# .gitleaks.toml itself is red whatever the change, so the rules never change in a range scanned.
set -euo pipefail

refuse() {
	echo "::error title=secrets::$1"
	exit 1
}

[ "$#" -eq 3 ] || refuse "usage: secrets.sh <hatch> <gitleaks> <gitleaks-base.toml>"
hatch=$1 gitleaks=$2 defaults_src=$3
sha_re='^[0-9a-f]{40}$'
zero=0000000000000000000000000000000000000000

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

# A base .gitleaks.toml is the rules, and its `[extend] useDefault = true` is rewritten to an [extend]
# path naming that copy: gitleaks's own rules come in without their path allowances, and the
# repository's own allowances, by path too, apply as written. What could take the defaults some other
# way is refused, as hatch refuses a rules file in the tree: outside comment lines, any \u, \U or \x
# (an escape can spell a key), the word extend in any letter case but on a line that is exactly
# [extend], and in that table any line but useDefault = true or false. A lone carriage return ends a
# line here, as it does for gitleaks.
args=(secrets --range "$range" --gitleaks "$gitleaks")
if git cat-file -e "$rules_at:.gitleaks.toml" 2>/dev/null; then
	rules="$dir/rules.toml"
	if ! why=$(git show "$rules_at:.gitleaks.toml" | tr '\r' '\n' | awk -v defaults="$defaults" -v rules="$rules" '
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
		refuse "the .gitleaks.toml at $rules_at is refused, ${why:-as it could not be read}"
	fi
	args+=(--config "$rules")
	echo "secrets: $range, with the rules of .gitleaks.toml at $rules_at, whose useDefault takes gitleaks's own rules less their allowances by path"
else
	args+=(--config "$defaults")
	echo "secrets: $range, with gitleaks's own rules less their allowances by path: there is no .gitleaks.toml at $rules_at"
fi
"$hatch" "${args[@]}"
