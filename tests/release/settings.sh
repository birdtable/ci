# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-settings.sh: skein's settings (four engine targets, install on two runners, os on macOS)
# give the plan: each engine target twice, once for build and once for rebuild, the install and os
# matrices (an archive's {version} filled, and the runners install-digest names marked), and the
# paths build uploads; the defaults (no engine, no install, no os, no install digest) run none of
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
    'INSTALL_COMMAND=go test -run TestTheReleaseArchiveRunsInAFreshHome ./internal/smoke' 'INSTALL_DIGEST=[]' \
    'OS=["macos-latest"]' 'OS_COMMAND=go test -count=1 ./...' OS_TIMEOUT_MINUTES=60 'PRIVATE_MODULES=[]' VISIBILITY=private \
    "ENGINE_IMAGE=buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18" SYSTEM_PACKAGES= "$@"
}
check() {
  settings
  want_exit 0
  want_out run '{"modules":false,"engine":true,"install":true,"os":true,"digest":false}'
  want_out engine '[{"pass":"build","target":"linux_amd64","os":"ubuntu-latest","cgo":false,"container":"buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18","slot":1},{"pass":"rebuild","target":"linux_amd64","os":"ubuntu-latest","cgo":false,"container":"buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18","slot":2},{"pass":"build","target":"darwin_arm64","os":"macos-15","cgo":false,"container":"","slot":3},{"pass":"rebuild","target":"darwin_arm64","os":"macos-15","cgo":false,"container":"","slot":4}]'
  want_out install '[{"os":"ubuntu-latest","archive":"skein_linux_amd64.tar.gz","digest":false,"slot":0},{"os":"macos-latest","archive":"skein_darwin_arm64.tar.gz","digest":false,"slot":0}]'
  want_out os '[{"os":"macos-latest"}]'
  want_says 'release-settings: v1.4.0; private modules none; engine linux_amd64 darwin_arm64; install ubuntu-latest macos-latest; install digest off; os macos-latest; assets *.tar.gz *.deb *.rpm and checksums.txt in dist'
  [ "$(sed -n '/^upload<</,/^RELEASE_UPLOAD_EOF$/p' "$out_dir/output" | tr '\n' '|')" = 'upload<<RELEASE_UPLOAD_EOF|dist/*.tar.gz|dist/*.deb|dist/*.rpm|dist/checksums.txt|RELEASE_UPLOAD_EOF|' ] ||
    fail "upload: got '$(tr '\n' '|' <"$out_dir/output")'"

  settings ENGINE_TARGETS='[]' INSTALL='[]' OS='[]' ENGINE_COMMAND= INSTALL_COMMAND= OS_COMMAND= NODE_VERSION=
  want_exit 0
  want_out run '{"modules":false,"engine":false,"install":false,"os":false,"digest":false}'
  want_out engine '[]'
  want_says 'release-settings: v1.4.0; private modules none; engine off; install off; install digest off; os off;'

  # A dry run: no tag, on main, and {version} is 0.0.0-dry.<the commit's first 7>; with a tag, off
  # main, on a tag's ref or with no commit it is refused, and so is a tag's run that names none.
  sha=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3
  settings TAG= DRY_RUN=true REF_TYPE=branch REF_NAME=main GIT_SHA=$sha \
    'INSTALL=[{"os":"ubuntu-latest","archive":"skein_{version}_linux_amd64.tar.gz"}]'
  want_exit 0
  want_out install '[{"os":"ubuntu-latest","archive":"skein_0.0.0-dry.6b3f0e2_linux_amd64.tar.gz","digest":false,"slot":0}]'
  want_says 'release-settings: a dry run; private modules none;'
  settings TAG=v1.4.0 DRY_RUN=true REF_TYPE=branch REF_NAME=main GIT_SHA=$sha
  want_exit 1
  want_says "refused: dry-run is set with the tag 'v1.4.0': a dry run has no tag"
  settings TAG= DRY_RUN=true REF_TYPE=branch REF_NAME=feature GIT_SHA=$sha
  want_exit 1
  want_says "refused: dry-run runs on main alone, not on branch 'feature'"
  settings TAG= DRY_RUN=true REF_TYPE=tag REF_NAME=main GIT_SHA=$sha
  want_exit 1
  want_says "refused: dry-run runs on main alone, not on tag 'main'"
  settings TAG= DRY_RUN=true REF_TYPE=branch REF_NAME=main GIT_SHA=
  want_exit 1
  want_says "refused: dry-run has no commit"
  settings TAG= DRY_RUN=false
  want_exit 1
  want_says "refused: tag '' is not vX.Y.Z"
  settings DRY_RUN=maybe
  want_exit 1
  want_says "refused: dry-run is 'maybe', not true or false"

  # {version} in an archive is the tag without its v, as GoReleaser names it, a test tag's too;
  # install-digest marks each row of the runners it names, for check to compare.
  settings TAG=v1.4.0-rc.2-ci-test.3 'INSTALL=[{"os":"ubuntu-latest","archive":"skein_{version}_linux_amd64.tar.gz"},{"os":"macos-latest","archive":"skein_{version}_darwin_arm64.tar.gz"},{"os":"windows-latest","archive":"skein_{version}_windows_amd64.zip"}]' \
    'INSTALL_DIGEST=["ubuntu-latest","macos-latest"]'
  want_exit 0
  want_jq run '.digest == true' 'digest: true'
  want_out install '[{"os":"ubuntu-latest","archive":"skein_1.4.0-rc.2-ci-test.3_linux_amd64.tar.gz","digest":true,"slot":1},{"os":"macos-latest","archive":"skein_1.4.0-rc.2-ci-test.3_darwin_arm64.tar.gz","digest":true,"slot":2},{"os":"windows-latest","archive":"skein_1.4.0-rc.2-ci-test.3_windows_amd64.zip","digest":false,"slot":0}]'
  want_says 'install ubuntu-latest macos-latest windows-latest; install digest ubuntu-latest macos-latest;'
  for bad in '[{"os":"ubuntu-latest","archive":"skein_{Version}.tar.gz"}]' '[{"os":"ubuntu-latest","archive":"skein_{version.tar.gz"}]' '[{"os":"ubuntu-latest","archive":"../skein.tar.gz"}]'; do
    settings "INSTALL=$bad"
    want_exit 1
    want_says 'refused: install is not a JSON list of {"os": "<runner>", "archive": "<name>"}, a name of [A-Za-z0-9_.-] and {version}'
  done
  for bad in '["ubuntu-latest", "ubuntu-latest"]' '"ubuntu-latest"' '["ubuntu latest"]' ''; do
    settings "INSTALL_DIGEST=$bad"
    want_exit 1
    want_says 'refused: install-digest is not a JSON list of runner labels, each once'
  done
  settings 'INSTALL_DIGEST=["ubuntu-latest"]'
  want_exit 1
  want_says 'refused: install-digest names one runner: name two or more'
  settings 'INSTALL_DIGEST=["ubuntu-latest","windows-latest"]'
  want_exit 1
  want_says 'refused: install-digest names windows-latest, which is not the os of exactly one row of install'
  settings 'INSTALL=[{"os":"ubuntu-latest","archive":"a.tar.gz"},{"os":"ubuntu-latest","archive":"b.tar.gz"},{"os":"macos-latest","archive":"c.tar.gz"}]' 'INSTALL_DIGEST=["ubuntu-latest","macos-latest"]'
  want_exit 1
  want_says 'refused: install-digest names ubuntu-latest, which is not the os of exactly one row of install'

  # The digests have an output for 8 targets, two passes each, and for 8 runners: a ninth of either is refused. A
  # slot counts the runners install-digest names alone, so a ninth row it does not name is let by.
  local targets runners archives
  targets=$(jq -nc '[range(1; 10) | {target: "linux_amd6\(.)", os: "ubuntu-latest"}]')
  settings "ENGINE_TARGETS=$targets"
  want_exit 1
  want_says 'refused: engine-targets names 9 targets: 8 at most, the digests go-release.yml has an output for'
  settings "ENGINE_TARGETS=$(jq -c '.[:8]' <<<"$targets")"
  want_exit 0
  want_jq engine 'map(.slot) == [range(1; 17)]' 'slots 1 to 16'
  runners=$(jq -nc '[range(1; 10) | "runner-\(.)"]')
  archives=$(jq -c 'map({os: ., archive: "\(.).tar.gz"})' <<<"$runners")
  settings "INSTALL=$archives" "INSTALL_DIGEST=$runners"
  want_exit 1
  want_says 'refused: install-digest names 9 runners: 8 at most, the digests go-release.yml has an output for'
  settings "INSTALL=$archives" "INSTALL_DIGEST=$(jq -c '.[1:]' <<<"$runners")"
  want_exit 0
  want_jq install 'map(.slot) == [range(0; 9)]' 'slots 0 to 8'

  # The private modules: a list of repository names, each once, turns on job modules.
  settings 'PRIVATE_MODULES=["corelib", "Nest.ui_2"]'
  want_exit 0
  want_jq run '.modules == true' 'modules: true'
  want_says 'private modules corelib Nest.ui_2;'
  # Each name as the token's repositories take it: a comma would add a repository to the token.
  local long
  long=$(printf 'a%.0s' {1..101})
  for bad in '[".."]' '["birdtable/corelib"]' '["../x"]' '[""]' '["corelib,uilib"]' '["corelib", "a b"]' "[\"$long\"]"; do
    settings "PRIVATE_MODULES=$bad"
    want_exit 1
    want_says "go-release: refused: private-modules names "
    want_says ", which is not a repository name: 1 to 100 letters, digits, '.', '_' or '-', not dots alone"
  done
  settings "PRIVATE_MODULES=[\"${long:1}\"]"
  want_exit 0
  settings 'PRIVATE_MODULES=["corelib", "corelib"]'
  want_exit 1
  want_says 'go-release: refused: private-modules names a repository twice'
  for bad in '"corelib"' '[1]' ''; do
    settings "PRIVATE_MODULES=$bad"
    want_exit 1
    want_says 'go-release: refused: private-modules is not a JSON list of repository names'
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

  # A cgo row: the windows_amd64 row first, each row's cgo carried into its two passes; cgo is a boolean.
  settings 'ENGINE_TARGETS=[{"target":"windows_amd64","os":"windows-latest","cgo":true},{"target":"linux_amd64","os":"ubuntu-22.04"}]'
  want_exit 0
  want_out engine '[{"pass":"build","target":"windows_amd64","os":"windows-latest","cgo":true,"container":"","slot":1},{"pass":"rebuild","target":"windows_amd64","os":"windows-latest","cgo":true,"container":"","slot":2},{"pass":"build","target":"linux_amd64","os":"ubuntu-22.04","cgo":false,"container":"buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18","slot":3},{"pass":"rebuild","target":"linux_amd64","os":"ubuntu-22.04","cgo":false,"container":"buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18","slot":4}]'
  # engine-image: a linux_* row builds in it and no other row does; empty builds every row on its
  # runner; a tag with no digest, or a digest that is not 64 hex, is refused.
  settings ENGINE_IMAGE= 'ENGINE_TARGETS=[{"target":"linux_arm64","os":"ubuntu-24.04-arm"}]'
  want_exit 0
  want_out engine '[{"pass":"build","target":"linux_arm64","os":"ubuntu-24.04-arm","cgo":false,"container":"","slot":1},{"pass":"rebuild","target":"linux_arm64","os":"ubuntu-24.04-arm","cgo":false,"container":"","slot":2}]'
  want_says 'engine image off'
  settings ENGINE_IMAGE=ghcr.io/birdtable/build:1@sha256:0000000000000000000000000000000000000000000000000000000000000000
  want_exit 0
  want_says 'engine image ghcr.io/birdtable/build:1@sha256:0000000000000000000000000000000000000000000000000000000000000000'
  settings ENGINE_IMAGE=buildpack-deps:jammy
  want_exit 1
  want_says "refused: engine-image 'buildpack-deps:jammy' is not an image named by its digest"
  settings ENGINE_IMAGE=buildpack-deps@sha256:7b73
  want_exit 1
  want_says "refused: engine-image 'buildpack-deps@sha256:7b73' is not an image named by its digest"
  # system-packages: Debian names, =version or not, by spaces or lines; anything apt-get reads as
  # an option or a removal is refused.
  settings "SYSTEM_PACKAGES=libgtk-3-dev libwebkit2gtk-4.1-dev=2.44.0-2
g++"
  want_exit 0
  settings 'SYSTEM_PACKAGES=libgtk-3-dev --allow-unauthenticated'
  want_exit 1
  want_says "refused: system-packages holds '--allow-unauthenticated', which is not a Debian package name"
  settings 'SYSTEM_PACKAGES=gcc-'
  want_exit 1
  want_says "refused: system-packages holds 'gcc-'"
  settings 'ENGINE_TARGETS=[{"target":"windows_amd64","os":"windows-latest","cgo":"yes"}]'
  want_exit 1
  want_says 'refused: engine-targets is not a JSON list'
  settings 'ENGINE_TARGETS=[{"target":"windows_amd64","os":"windows-latest","cgo":true,"cc":"gcc"}]'
  want_exit 1
  want_says 'refused: engine-targets is not a JSON list'
  settings "CGO_CFLAGS=-O2"$'\n'"-g"
  want_exit 1
  want_says 'refused: cgo-cflags holds a newline'
  settings SOURCE_DATE_EPOCH_IN=yesterday
  want_exit 1
  want_says 'refused: source-date-epoch is not empty or seconds since 1970'
  settings SOURCE_DATE_EPOCH_IN=1765000000
  want_exit 0
}
break_file=go-lib/release-settings.sh
break_from='engine=$(jq -c --arg image "${ENGINE_IMAGE:-}" '\''[.[] as $t | ("build", "rebuild") |'
break_to='engine=$(jq -c --arg image "${ENGINE_IMAGE:-}" '\''[.[] as $t | ("build") |'
