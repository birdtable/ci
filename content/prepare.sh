#!/usr/bin/env bash
# content/prepare.sh: runs the caller's prepare script, content.yml's validate job's first step of
# its own. Run from the root of the repository, checked out at the commit under test:
#
#   bash content/prepare.sh <path>
#
# The path is the prepare setting: a file git tracks in the repository, named from its root, run
# with bash. It is refused, before anything runs, when it is absolute, climbs out with .., holds a
# character outside [A-Za-z0-9._/-], or is not a tracked regular file. What the script writes to
# GITHUB_PATH and GITHUB_ENV reaches the validate step after it, on the same runner: that is how a
# repository installs a tool validate runs, such as a pinned release checked against its sha256
# (docs/presets.md, "A prepare script").
set -euo pipefail

refuse() {
	echo "::error title=prepare::$1"
	exit 1
}

[ "$#" -eq 1 ] || refuse "usage: prepare.sh <path>"
p=$1
[[ $p =~ ^[A-Za-z0-9._/-]+$ ]] || refuse "the prepare setting holds a character outside [A-Za-z0-9._/-]: name a file from the repository's root"
case /$p/ in
//*) refuse "the prepare setting is an absolute path: name a file from the repository's root" ;;
*/../* | */./*) refuse "the prepare setting holds a . or .. part: name a file from the repository's root" ;;
esac
# One index entry, a regular file's: a folder lists many, a symbolic link is 120000, an untracked
# file none.
mode=$(git ls-files -s -- "$p" | awk '{print $1}')
case $mode in 100644 | 100755) ;; *) refuse "the prepare setting, $p, is not a file git tracks in the repository" ;; esac
[ -f "$p" ] && [ ! -L "$p" ] || refuse "the prepare setting, $p, is not a regular file in the checkout"

echo "prepare: $p"
bash "./$p"
