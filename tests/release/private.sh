# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh and the visibility of the repository: private-modules is refused before anything
# runs unless the repository is private, since the modules job uploads the modules' source as a run
# artifact and a public repository's run serves its artifacts to anyone; internal and an unread
# visibility are refused too. With private-modules empty, any visibility runs.
settings() { # $@ NAME=value over a release with no engine, install or os
  run go-lib/release-settings.sh TAG=v1.4.0 NOTES_DIR=.changes GO_VERSION_FILE=go.mod NODE_VERSION= \
    'ENGINE_TARGETS=[]' ENGINE_COMMAND= ENGINE_PATH=.tools/engine 'BUILD_COMMAND=goreleaser release --clean' \
    DIST=dist 'ASSETS=*.tar.gz' CHECKSUMS=checksums.txt 'INSTALL=[]' INSTALL_COMMAND= 'INSTALL_DIGEST=[]' 'OS=[]' OS_COMMAND= \
    OS_TIMEOUT_MINUTES=60 "$@"
}
check() {
  settings 'PRIVATE_MODULES=["corelib"]' VISIBILITY=private
  want_exit 0
  want_jq run '.modules == true' 'modules: true'

  for v in public internal ''; do
    settings 'PRIVATE_MODULES=["corelib"]' "VISIBILITY=$v"
    want_exit 1
    want_says "::error title=go-lib::go-release: refused: private-modules is set, but the repository is '$v', not private"
    want_out run '<unset>'
  done

  for v in public internal ''; do
    settings 'PRIVATE_MODULES=[]' "VISIBILITY=$v"
    want_exit 0
    want_jq run '.modules == false' 'modules: false'
  done
}
break_file=go-lib/release-settings.sh
break_from='[ "$modules" -eq 0 ] || [ "${VISIBILITY:-}" = private ] ||'
break_to='[ "$modules" -eq 0 ] || [ "${VISIBILITY:-}" = private ] || true ||'
