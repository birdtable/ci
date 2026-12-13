# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# module-live.sh settings: skein's settings (one program, two runners) give the plan, the default (no
# package) installs nothing, and each setting it cannot use is refused, naming it, before anything runs.
settings() { # $@ NAME=value over skein's settings
  run go-lib/module-live.sh STEP=settings MODULE=github.com/birdtable/skein TAG=v0.4.3 \
    'PACKAGES=["github.com/birdtable/skein/cmd/skein"]' 'RUNNERS=["ubuntu-latest", "macos-latest"]' "$@"
}
refused() { # $1 what the refusal says, $2... NAME=value
  local says=$1
  shift
  settings "$@"
  want_exit 1
  want_says "$says"
}
check() {
  settings
  want_exit 0
  want_out packages '["github.com/birdtable/skein/cmd/skein"]'
  want_out runners '["ubuntu-latest","macos-latest"]'
  want_out install true

  settings 'PACKAGES=[]'
  want_exit 0
  want_out install false
  settings PACKAGES=
  want_exit 0
  want_out install false
  settings 'PACKAGES=["github.com/birdtable/skein"]'
  want_exit 0
  want_out install true

  refused "module: 'birdtable/skein' is not a module path" MODULE=birdtable/skein
  refused "module: 'github.com/birdtable/skein;x' is not a module path" 'MODULE=github.com/birdtable/skein;x'
  refused "module: '' is not a module path" MODULE=
  refused "tag: 'v1.2' is not a release tag" TAG=v1.2
  refused "tag: 'v1.2.3-beta' is not a release tag" TAG=v1.2.3-beta
  refused "tag: 'main' is not a release tag" TAG=main
  refused "version-args: 'a;b' is not words" 'VERSION_ARGS=a;b'
  refused "packages: '{}' is not a JSON list" 'PACKAGES={}'
  refused "packages: '[1]' is not a JSON list" 'PACKAGES=[1]'
  refused "packages: 'github.com/birdtable/other/cmd/x' is not github.com/birdtable/skein or a package below it" 'PACKAGES=["github.com/birdtable/other/cmd/x"]'
  refused "packages: 'github.com/birdtable/skeinx' is not github.com/birdtable/skein or a package below it" 'PACKAGES=["github.com/birdtable/skeinx"]'
  refused "packages: 'github.com/birdtable/skein/...' is not one package path" 'PACKAGES=["github.com/birdtable/skein/..."]'
  refused "packages: 'github.com/birdtable/skein/cmd/skein@v1.0.0' is not one package path" 'PACKAGES=["github.com/birdtable/skein/cmd/skein@v1.0.0"]'
  refused "packages: 'github.com/birdtable/skein//x' is not one package path" 'PACKAGES=["github.com/birdtable/skein//x"]'
  refused "packages: a package is listed twice" 'PACKAGES=["github.com/birdtable/skein/cmd/skein", "github.com/birdtable/skein/cmd/skein"]'
  refused "runners: '[]' is not a JSON list of runner labels" 'RUNNERS=[]'
  refused "runners: 'ubuntu-latest' is not a JSON list of runner labels" RUNNERS=ubuntu-latest
  refused "runners: 'ubuntu latest' is not a runner label" 'RUNNERS=["ubuntu latest"]'
  refused "runners: a runner is listed twice" 'RUNNERS=["macos-latest", "macos-latest"]'
  run go-lib/module-live.sh STEP=other MODULE=github.com/birdtable/skein TAG=v0.4.3
  want_exit 1
  want_says "the step 'other' is not settings, install or fetch"
}
break_file=go-lib/module-live.sh
break_from='[ "$(jq '"'"'length'"'"' <<<"$packages")" = "$(jq '"'"'unique | length'"'"' <<<"$packages")" ] || err'
break_to='true || err'
