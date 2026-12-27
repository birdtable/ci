# shellcheck shell=bash disable=SC2016
# The settings of the release-settings.sh cases: skein's, with what a case puts over them.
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
dry_run() { # $@ NAME=value over skein's settings, in a dry run
  settings TAG= DRY_RUN=true REF_TYPE=branch REF_NAME=main GIT_SHA=6b3f0e2d9c8a7b6f5e4d3c2b1a09f8e7d6c5b4a3 "$@"
}
