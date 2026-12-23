# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Stand-ins for the playwright-deps-* cases of actions/playwright-system-packages/install.sh: sudo, id,
# uname, dpkg and npx on PATH. NPX_PLAN names one behaviour a try: hang (deaf to the soft signal),
# linger (ends on the soft signal and leaves a deaf child holding its output), serve or fail. DPKG_PLAN names dpkg's exits in turn.
deps=actions/playwright-system-packages/install.sh

deps_stubs() {
  mkdir -p "$out_dir/etc/sources.list.d" "$work"
  rm -f "$out_dir"/calls "$out_dir"/npx.n "$out_dir"/dpkg.n "$out_dir"/pids "$out_dir"/etc/apt-mirrors.txt
  : >"$out_dir/calls"
  printf 'http://azure.archive.ubuntu.com/ubuntu/\tpriority:1\n' >"$out_dir/etc/apt-mirrors.txt"
  printf 'Types: deb\nURIs: mirror+file:%s\n' "$out_dir/etc/apt-mirrors.txt" >"$out_dir/etc/sources.list.d/ubuntu.sources"
  stub_cmd sudo 'echo "sudo $*" >>"$CALLS"; exec "$@"'
  stub_cmd id 'echo 1000'
  stub_cmd uname 'echo Linux'
  stub_cmd dpkg 'n=$(cat "$STATE/dpkg.n" 2>/dev/null || echo 0); echo $((n + 1)) >"$STATE/dpkg.n"
plan=($DPKG_PLAN); echo "dpkg $*" >>"$CALLS"; exit "${plan[$n]:-0}"'
  stub_cmd npx 'n=$(cat "$STATE/npx.n" 2>/dev/null || echo 0); echo $((n + 1)) >"$STATE/npx.n"
plan=($NPX_PLAN); echo "npx $*" >>"$CALLS"
case ${plan[$n]:-serve} in
hang) echo "Get:1 http://slow.example/ubuntu noble/main a"; trap "" TERM; echo $$ >>"$STATE/pids"; sleep 8 ;;
linger) echo "Get:1 http://slow.example/ubuntu noble/main a"; sh -c '\''trap "" TERM; echo $$ >>"$STATE/pids"; exec sleep 8'\'' & wait ;;
fail) exit 7 ;;
serve) echo "Get:1 https://fast.example/ubuntu noble/main a" ;;
esac'
}

deps_run() { # $@ NAME=value, over the defaults of a hosted runner
  run "$deps" BROWSERS=chromium TRY_SECONDS=1 PW_KILL_SECONDS=1 RUNNER_ENVIRONMENT=github-hosted \
    "PW_APT_ETC=$out_dir/etc" "CALLS=$out_dir/calls" "STATE=$out_dir" NPX_PLAN=serve DPKG_PLAN=0 "$@"
}

tries() { grep -c '^npx ' "$out_dir/calls" || true; }
