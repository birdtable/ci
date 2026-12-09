#!/usr/bin/env bash
# content/secrets.sh: content.yml's secrets job. Run from the root of a full clone of the repository
# it scans, checked out at the commit under test:
#
#   bash content/secrets.sh <hatch> <gitleaks>
#
# It reads the event from env: EVENT (pull_request or push), and BASE and HEAD for a pull request,
# BEFORE and SHA for a push. hatch secrets runs the pinned gitleaks over the commits the run brings:
# a pull request's, from its base to its head, or a push's, from the commit the branch was at to the
# one pushed (the pushed commit alone when no earlier one is named). The rules are the
# .gitleaks.toml of the base a pull request goes into, or of the pushed commit, so a pull request
# cannot loosen its own scan; with none there, gitleaks's own rules. hatch is red unless gitleaks
# scanned what git says the range adds, reads gitleaks:allow as any line, and refuses a
# .gitleaksignore and any path holding gitleaks.toml in what it scans: a range that changes the
# .gitleaks.toml itself is red whatever the change, so the rules never change in a range scanned.
set -euo pipefail

refuse() {
	echo "::error title=secrets::$1"
	exit 1
}

[ "$#" -eq 2 ] || refuse "usage: secrets.sh <hatch> <gitleaks>"
hatch=$1 gitleaks=$2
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

args=(secrets --range "$range" --gitleaks "$gitleaks")
if git cat-file -e "$rules_at:.gitleaks.toml" 2>/dev/null; then
	rules=$(mktemp "${RUNNER_TEMP:-/tmp}/gitleaks.XXXXXX")
	git show "$rules_at:.gitleaks.toml" >"$rules"
	args+=(--config "$rules")
	echo "secrets: $range, with the rules of .gitleaks.toml at $rules_at"
else
	echo "secrets: $range, with gitleaks's own rules: there is no .gitleaks.toml at $rules_at"
fi
"$hatch" "${args[@]}"
