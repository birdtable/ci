# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tools.sh for the shared tools folder (RELEASE_ONLY): a release binary is checked against its sha256 and put
# in the folder, a build line is passed over (no go install runs), and the job's own SETUP_GO_LIB_BIN is
# left as it is. Without RELEASE_ONLY the build line is built and SETUP_GO_LIB_BIN is set, as before.
break_file=actions/setup-go-lib/tools.sh
break_from='    if [ -n "${RELEASE_ONLY:-}" ]; then continue; fi'
break_to='    if false; then continue; fi'
check() {
  local body sum
  body='#!/bin/sh
echo planted'
  if command -v sha256sum >/dev/null; then sum=$(printf '%s\n' "$body" | sha256sum | cut -d' ' -f1); else sum=$(printf '%s\n' "$body" | shasum -a 256 | cut -d' ' -f1); fi
  stub_cmd curl 'out=; prev=
for a in "$@"; do [ "$prev" = -o ] && out=$a; prev=$a; done
printf "%s\n" "#!/bin/sh" "echo planted" > "$out"'
  stub_cmd go 'echo "go ran: $*" >&2; exit 1'
  put tools.lock "# planted" "tool linux amd64 $sum https://example.com/tool" "other build example.com/x/cmd/other@v1.0.0"
  mkdir -p "$out_dir"
  : >"$out_dir/path"
  : >"$out_dir/env"
  run actions/setup-go-lib/tools.sh "LOCK=tools.lock" "BIN=$work/shared" "BUILT=$work/built" TOOLS_GOOS=linux TOOLS_GOARCH=amd64 \
    "GITHUB_PATH=$out_dir/path" "GITHUB_ENV=$out_dir/env" RELEASE_ONLY=1
  want_exit 0
  [ -x "$work/shared/tool" ] || fail "the release binary is not in the shared folder"
  [ ! -e "$work/shared/other" ] || fail "a build line was installed into the shared folder"
  want_not_says "go ran"
  grep -q 'shared' "$out_dir/path" || fail "the shared folder is not on PATH"
  ! grep -q SETUP_GO_LIB_BIN "$out_dir/env" || fail "the shared folder took the place of SETUP_GO_LIB_BIN"
  # The job's own tools step, with no RELEASE_ONLY, still builds and sets it.
  stub_cmd go 'mkdir -p "$GOBIN" && printf "#!/bin/sh\n" > "$GOBIN/other" && chmod +x "$GOBIN/other"'
  : >"$out_dir/env"
  run actions/setup-go-lib/tools.sh "LOCK=tools.lock" "BIN=$work/own" "BUILT=$work/built" TOOLS_GOOS=linux TOOLS_GOARCH=amd64 \
    "GITHUB_PATH=$out_dir/path" "GITHUB_ENV=$out_dir/env"
  want_exit 0
  [ -x "$work/own/other" ] || fail "the job's own step did not build the build line"
  grep -q SETUP_GO_LIB_BIN "$out_dir/env" || fail "the job's own step did not set SETUP_GO_LIB_BIN"
  # A folder restored whole from the cache is only put on PATH: nothing is read, installed or downloaded.
  stub_cmd curl 'echo "curl ran" >&2; exit 1'
  : >"$out_dir/path"
  run actions/setup-go-lib/tools.sh "LOCK=tools.lock" "BIN=$work/cached" "BUILT=$work/built" "GITHUB_PATH=$out_dir/path" PATH_ONLY=1
  want_exit 0
  want_not_says "curl ran"
  grep -q cached "$out_dir/path" || fail "the restored folder is not on PATH"
}
