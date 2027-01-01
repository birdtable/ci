# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh: the container of a windows_amd64 row is given these variables and no other, whatever
# the job holds: no token, no secret, and none of the runner's own.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI names want
  windows_linux
  container CGO_ENABLED=1 GOFLAGS=-trimpath CGO_CFLAGS=-O2 CGO_LDFLAGS= CGO_LDFLAGS_FOR_TARGET=-v \
    SOURCE_DATE_EPOCH=1 ENGINE_BUILD_ID= GITHUB_TOKEN=t0 GH_TOKEN=t1 ACTIONS_RUNTIME_TOKEN=t2 \
    ACTIONS_ID_TOKEN_REQUEST_TOKEN=t3 ACTIONS_ID_TOKEN_REQUEST_URL=u SOME_SECRET=t4
  want_exit 0
  want="BIRDTABLE_CI CC_FOR_TARGET CGO CGO_CFLAGS CGO_ENABLED CGO_LDFLAGS CGO_LDFLAGS_FOR_TARGET CXX_FOR_TARGET"
  want="$want DRY_RUN ENGINE_BUILD_ID ENGINE_COMMAND GOCACHE GOFLAGS GOMODCACHE GOROOT GOTOOLCHAIN HOME MINGW_DEBS"
  want="$want PATH RUN_AS SOURCE_DATE_EPOCH SYSTEM_PACKAGES TARGET VERSION"
  names=$(sed -n 's/^in: \([A-Z_]*\)=.*/\1/p' "$out_dir/log" | LC_ALL=C sort | tr '\n' ' ')
  [ "${names% }" = "$want" ] || fail "the container is given: $names"
}
break_file=go-lib/release-container.sh
break_from='envs=(-e "ENGINE_COMMAND"'
break_to='envs=(-e "GITHUB_TOKEN" -e "ENGINE_COMMAND"'
