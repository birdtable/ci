# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: a row whose rebuild is "dry-run" has no rebuild leg on a tag, and its build leg says it
# is built once; each other row keeps both legs and its slots. In a dry run the row has both legs, and no
# leg says once. "always" is the default: the same matrix as with no rebuild at all.
# shellcheck source=tests/release/settings-common.sh
. "$suite_dir/settings-common.sh"
targets() { # $1 the rebuild of windows_amd64 and darwin_arm64, as JSON (empty: none)
  printf 'ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest"},{"target":"windows_amd64","os":"windows-latest"%s},{"target":"darwin_arm64","os":"macos-15"%s}]' \
    "${1:+,\"rebuild\":$1}" "${1:+,\"rebuild\":$1}"
}
check() {
  local both='[.[] | [.pass, .target, .slot]] == [["build","linux_amd64",1],["rebuild","linux_amd64",2],["build","windows_amd64",3],["rebuild","windows_amd64",4],["build","darwin_arm64",5],["rebuild","darwin_arm64",6]]'
  local plain

  # On a tag: one leg, which says so, and the slot of the other is left empty.
  settings "$(targets '"dry-run"')"
  want_exit 0
  want_jq engine '[.[] | [.pass, .target, .slot]] == [["build","linux_amd64",1],["rebuild","linux_amd64",2],["build","windows_amd64",3],["build","darwin_arm64",5]]' \
    'no rebuild leg for windows_amd64 and darwin_arm64, and each slot kept'
  want_jq engine '[.[] | select(has("once")) | [.target, .once]] == [["windows_amd64",true],["darwin_arm64",true]]' \
    'once: true on the legs of windows_amd64 and darwin_arm64 alone'
  want_says 'engine linux_amd64 windows_amd64 darwin_arm64; install'
  want_says '; engine built once: windows_amd64 darwin_arm64'
  plain=$(got engine)

  # A test tag is a tag: the same matrix.
  settings "$(targets '"dry-run"')" TAG=v1.4.0-ci-test
  want_exit 0
  want_out engine "$plain"

  # In a dry run: both legs.
  dry_run "$(targets '"dry-run"')"
  want_exit 0
  want_jq engine "$both" 'both legs of each target in a dry run'
  want_jq engine 'all(.[]; has("once") | not)' 'no leg that says once in a dry run'
  want_not_says 'built once'

  # "always", or nothing: both legs on a tag, and the same matrix.
  settings "$(targets '')"
  want_exit 0
  want_jq engine "$both" 'both legs of each target with no rebuild set'
  want_jq engine 'all(.[]; has("once") | not)' 'no leg that says once with no rebuild set'
  plain=$(got engine)
  settings "$(targets '"always"')"
  want_exit 0
  want_out engine "$plain"
  want_not_says 'built once'
}
break_file=go-lib/release-settings.sh
break_from='once: ($t.rebuild == "dry-run" and ($dry | not))'
break_to='once: ($t.rebuild == "dry-run")'
