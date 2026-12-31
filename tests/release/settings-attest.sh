# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: attest is for a public repository. In a private or an internal one, or one whose
# visibility is not said, it is refused by name, in a dry run as on a tag; off, no visibility matters.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
check() {
  local v run
  for run in settings dry_run; do
    "$run" ATTEST=true VISIBILITY=public
    want_exit 0
    for v in private internal ''; do
      "$run" ATTEST=true "VISIBILITY=$v"
      want_exit 1
      want_says "::error title=go-lib::go-release: refused: attest is set, but the repository is '$v', not public: only a public repository's release is signed"
      "$run" ATTEST=false "VISIBILITY=$v"
      want_exit 0
    done
  done
  settings ATTEST=yes VISIBILITY=public
  want_exit 1
  want_says "go-release: refused: attest is 'yes', not true or false"
}
break_file=go-lib/release-settings.sh
break_from='  [ "${VISIBILITY:-}" = public ] ||'
break_to='  [ "${VISIBILITY:-}" != private ] ||'
