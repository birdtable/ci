# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: skein's settings (four engine targets, install on two runners, os on macOS)
# give the plan: each engine target twice, once for build and once for rebuild, the install and os
# matrices, and the paths build uploads; the defaults (no engine, no install, no os) run none of
# those. Each setting it cannot use is refused, naming it, before anything runs.
settings() { # $@ NAME=value over skein's settings
  run go-lib/release-settings.sh TAG=v1.4.0 NOTES_DIR=.changes GO_VERSION_FILE=go.mod NODE_VERSION=24 \
    'ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest"},{"target":"darwin_arm64","os":"macos-15"}]' \
    'ENGINE_COMMAND=task release-engine TARGET="$TARGET"' ENGINE_PATH=.tools/engine \
    'BUILD_COMMAND=.tools/bin/goreleaser release --clean --skip=publish' DIST=dist \
    "ASSETS=*.tar.gz
*.deb
  *.rpm  " CHECKSUMS=checksums.txt \
    'INSTALL=[{"os":"ubuntu-latest","archive":"skein_linux_amd64.tar.gz"},{"os":"macos-latest","archive":"skein_darwin_arm64.tar.gz"}]' \
    'INSTALL_COMMAND=go test -run TestTheReleaseArchiveRunsInAFreshHome ./internal/smoke' \
    'OS=["macos-latest"]' 'OS_COMMAND=go test -count=1 ./...' OS_TIMEOUT_MINUTES=60 'PRIVATE_MODULES=[]' VISIBILITY=private "$@"
}
check() {
  settings
  want_exit 0
  want_out run '{"modules":false,"engine":true,"install":true,"os":true}'
  want_out engine '[{"pass":"build","target":"linux_amd64","os":"ubuntu-latest"},{"pass":"rebuild","target":"linux_amd64","os":"ubuntu-latest"},{"pass":"build","target":"darwin_arm64","os":"macos-15"},{"pass":"rebuild","target":"darwin_arm64","os":"macos-15"}]'
  want_out install '[{"os":"ubuntu-latest","archive":"skein_linux_amd64.tar.gz"},{"os":"macos-latest","archive":"skein_darwin_arm64.tar.gz"}]'
  want_out os '[{"os":"macos-latest"}]'
  want_says 'release-settings: v1.4.0; private modules none; engine linux_amd64 darwin_arm64; install ubuntu-latest macos-latest; os macos-latest; assets *.tar.gz *.deb *.rpm and checksums.txt in dist'
  [ "$(sed -n '/^upload<</,/^RELEASE_UPLOAD_EOF$/p' "$out_dir/output" | tr '\n' '|')" = 'upload<<RELEASE_UPLOAD_EOF|dist/*.tar.gz|dist/*.deb|dist/*.rpm|dist/checksums.txt|RELEASE_UPLOAD_EOF|' ] ||
    fail "upload: got '$(tr '\n' '|' <"$out_dir/output")'"

  settings ENGINE_TARGETS='[]' INSTALL='[]' OS='[]' ENGINE_COMMAND= INSTALL_COMMAND= OS_COMMAND= NODE_VERSION=
  want_exit 0
  want_out run '{"modules":false,"engine":false,"install":false,"os":false}'
  want_out engine '[]'
  want_says 'release-settings: v1.4.0; private modules none; engine off; install off; os off;'

  # The private modules: a list of repository names, each once, turns on job modules.
  settings 'PRIVATE_MODULES=["corelib", "Nest.ui_2"]'
  want_exit 0
  want_jq run '.modules == true' 'modules: true'
  want_says 'private modules corelib Nest.ui_2;'
  for bad in '[".."]' '["corelib", "corelib"]' '["birdtable/corelib"]' '["../x"]' '"corelib"' '[""]' ''; do
    settings "PRIVATE_MODULES=$bad"
    want_exit 1
    want_says "private-modules is not a JSON list of repository names, each once"
  done

  settings TAG=v1.4.0-rc.2-ci-test.3
  want_exit 0

  settings TAG=1.4.0
  want_exit 1
  want_says "::error title=go-lib::go-release: refused: tag '1.4.0' is not vX.Y.Z"
  settings TAG=v1.4.0-beta
  want_exit 1
  want_says "refused: tag 'v1.4.0-beta'"
  settings NOTES_DIR=../notes
  want_exit 1
  want_says 'refused: notes-dir is not a folder inside the repository'
  settings NODE_VERSION=lts
  want_exit 1
  want_says 'refused: node-version is not empty or a Node version'
  settings 'BUILD_COMMAND=  '
  want_exit 1
  want_says 'refused: build-command is empty'
  settings 'ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu-latest"},{"target":"linux_amd64","os":"ubuntu-24.04-arm"}]'
  want_exit 1
  want_says 'refused: engine-targets is not a JSON list'
  settings 'ENGINE_TARGETS=[{"target":"linux_amd64","os":"ubuntu latest"}]'
  want_exit 1
  want_says 'refused: engine-targets is not a JSON list'
  settings ENGINE_COMMAND=
  want_exit 1
  want_says 'refused: engine-targets names targets but engine-command is empty'
  settings ENGINE_PATH=/opt/engine
  want_exit 1
  want_says 'refused: engine-path is not a folder inside the repository'
  settings 'ASSETS=../*.tar.gz'
  want_exit 1
  want_says "refused: assets: '../*.tar.gz' is not a file name or glob inside dist"
  settings 'ASSETS=  '
  want_exit 1
  want_says 'refused: assets names no file'
  settings CHECKSUMS=sub/checksums.txt
  want_exit 1
  want_says 'refused: checksums is not a file name inside dist'
  settings 'INSTALL=[{"os":"ubuntu-latest"}]'
  want_exit 1
  want_says 'refused: install is not a JSON list'
  settings INSTALL_COMMAND=
  want_exit 1
  want_says 'refused: install names runners but install-command is empty'
  settings 'OS=macos-latest'
  want_exit 1
  want_says 'refused: os is not a JSON list of runner labels'
  settings OS_COMMAND=
  want_exit 1
  want_says 'refused: os names runners but os-command is empty'
  settings OS_TIMEOUT_MINUTES=0
  want_exit 1
  want_says 'refused: os-timeout-minutes is not a number of minutes from 1 to 999'
}
break_file=go-lib/release-settings.sh
break_from='engine=$(jq -c '\''[.[] as $t | ("build", "rebuild") |'
break_to='engine=$(jq -c '\''[.[] as $t | ("build") |'
