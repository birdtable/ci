# shellcheck shell=bash
# The one rule for a script a caller names in a setting: a file git tracks in the repository, named from its root.
# Sourced by content/prepare.sh, go-lib/proof-join-source.sh and go-lib/proof-join-script.sh, and run from the root of
# the caller's checkout.
#
# script_path_refusal <the setting's name> <path> returns 0 when the path is such a file. It prints why and returns 1
# when the path is absolute, climbs out with .., holds a character outside [A-Za-z0-9._/-], or is not a tracked
# regular file.
script_path_refusal() {
	local name=$1 p=$2 mode
	if ! [[ $p =~ ^[A-Za-z0-9._/-]+$ ]]; then
		echo "the $name setting holds a character outside [A-Za-z0-9._/-]: name a file from the repository's root"
		return 1
	fi
	case /$p/ in
	//*)
		echo "the $name setting is an absolute path: name a file from the repository's root"
		return 1
		;;
	*/../* | */./*)
		echo "the $name setting holds a . or .. part: name a file from the repository's root"
		return 1
		;;
	esac
	# One index entry, a regular file's: a folder lists many, a symbolic link is 120000, an untracked
	# file none.
	mode=$(git ls-files -s -- "$p" | awk '{print $1}')
	case $mode in
	100644 | 100755) ;;
	*)
		echo "the $name setting, $p, is not a file git tracks in the repository"
		return 1
		;;
	esac
	if [ ! -f "$p" ] || [ -L "$p" ]; then
		echo "the $name setting, $p, is not a regular file in the checkout"
		return 1
	fi
}
