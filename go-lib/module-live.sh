#!/usr/bin/env bash
# go-module-live.yml's steps: a published tag of a public Go module, as a stranger meets it. Its page:
# docs/go-module-live.md. The step is $1, or STEP:
#
#   settings  holds MODULE, TAG, PACKAGES (a JSON list) and RUNNERS (a JSON list) to their shapes, and
#             writes to GITHUB_OUTPUT packages and runners (compact JSON) and install (true when
#             PACKAGES names one package or more).
#   install   from an empty home, with no token, no GOPRIVATE and the public proxy alone, go installs
#             each package of PACKAGES at TAG, and is red unless each one's program is there, and,
#             when VERSION_ARGS (words, one space apart) is set, says the TAG when run with them.
#   fetch     from an empty folder, through the public proxy alone and the checksum database, downloads
#             MODULE at TAG and holds what it got to TAG; then requests MODULE@TAG of pkg.go.dev, which
#             is what makes pkg.go.dev list it, retrying while it fetches.
#
# The proxy, the checksum database and pkg.go.dev are birdtable/ci's, never the caller's: the workflow
# sets none of MODULE_LIVE_PROXY, MODULE_LIVE_SUMDB, MODULE_LIVE_SITE, MODULE_LIVE_RETRIES and
# MODULE_LIVE_DELAY, which only the fixtures (tests/module-live) set, to a folder and no waiting.
set -euo pipefail

step=${1:-${STEP:-}}
proxy=${MODULE_LIVE_PROXY:-https://proxy.golang.org}
sumdb=${MODULE_LIVE_SUMDB:-sum.golang.org}
site=${MODULE_LIVE_SITE:-https://pkg.go.dev}
retries=${MODULE_LIVE_RETRIES:-10}
delay=${MODULE_LIVE_DELAY:-30}

err() {
  echo "::error title=go-module-live::$1"
  exit 1
}

# A module path: a domain with a dot, then one element or more; the characters go accepts in a path.
module_re='^[a-z0-9-]+(\.[a-z0-9-]+)+(/[A-Za-z0-9._~+-]+)+$'
tag_re='^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$'

held() { # MODULE and TAG, held to their shapes
  [[ ${MODULE:-} =~ $module_re ]] || err "module: '${MODULE:-}' is not a module path such as github.com/birdtable/skein"
  [[ ${TAG:-} =~ $tag_re ]] || err "tag: '${TAG:-}' is not a release tag, vX.Y.Z or vX.Y.Z-rc.N"
}

# clean runs go with nothing of the runner's but PATH: an empty home, the public proxy alone and the
# checksum database, no GOPRIVATE, no token, no git credentials.
clean() { # $1 the empty home, $2... the go command's arguments
  local home=$1
  shift
  env -i PATH="$PATH" HOME="$home" GOPATH="$home/go" GOBIN="$home/bin" GOCACHE="$home/cache" \
    GOMODCACHE="$home/mod" GOENV=off GOWORK=off GOFLAGS= GOTOOLCHAIN=auto \
    GOPROXY="$proxy" GOSUMDB="$sumdb" GOPRIVATE= GONOPROXY= GONOSUMDB= GOINSECURE= \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 go "$@"
}

case $step in
settings)
  held
  packages=$(jq -ce 'if type == "array" and all(.[]; type == "string") then . else error("not a list of strings") end' <<<"${PACKAGES:-[]}" 2>/dev/null) ||
    err "packages: '${PACKAGES:-}' is not a JSON list of package paths"
  while IFS= read -r p; do
    [ "$p" = "$MODULE" ] || [[ $p == "$MODULE"/* ]] || err "packages: '$p' is not $MODULE or a package below it"
    [[ $p =~ ^[A-Za-z0-9._~+/-]+$ ]] && [[ $p != *//* ]] && [[ $p != */ ]] && [[ $p != *...* ]] ||
      err "packages: '$p' is not one package path (no '...', no '@', no empty element)"
  done < <(jq -r '.[]' <<<"$packages")
  [ "$(jq 'length' <<<"$packages")" = "$(jq 'unique | length' <<<"$packages")" ] || err "packages: a package is listed twice"
  runners=$(jq -ce 'if type == "array" and length > 0 and all(.[]; type == "string") then . else error("") end' <<<"${RUNNERS:-}" 2>/dev/null) ||
    err "runners: '${RUNNERS:-}' is not a JSON list of runner labels, one or more"
  while IFS= read -r r; do
    [[ $r =~ ^[A-Za-z0-9_.-]+$ ]] || err "runners: '$r' is not a runner label"
  done < <(jq -r '.[]' <<<"$runners")
  [ "$(jq 'length' <<<"$runners")" = "$(jq 'unique | length' <<<"$runners")" ] || err "runners: a runner is listed twice"
  [[ -z ${VERSION_ARGS:-} || ${VERSION_ARGS} =~ ^[A-Za-z0-9._=-]+( [A-Za-z0-9._=-]+)*$ ]] ||
    err "version-args: '${VERSION_ARGS}' is not words of letters, digits, dot, underscore, equals and dash, one space apart"
  install=false
  [ "$(jq 'length' <<<"$packages")" -gt 0 ] && install=true
  {
    echo "packages=$packages"
    echo "runners=$runners"
    echo "install=$install"
  } >>"${GITHUB_OUTPUT:?}"
  echo "go-module-live: $MODULE at $TAG; install $packages on $runners: $install"
  ;;
install)
  held
  home=$(mktemp -d)
  exe=$(go env GOEXE)
  go version
  while IFS= read -r p; do
    (cd "$home" && clean "$home" install "$p@$TAG") || err "install: go install $p@$TAG from an empty home through $proxy failed"
    name=${p##*/}
    if [[ $name =~ ^v[0-9]+$ ]]; then # a major version suffix: the program is named by the element before it
      rest=${p%/*}
      name=${rest##*/}
    fi
    [ -f "$home/bin/$name$exe" ] || err "install: go install $p@$TAG left no program $name$exe"
    if [ -n "${VERSION_ARGS:-}" ]; then # the program says the tag it was installed at
      ran=0
      # shellcheck disable=SC2086
      said=$(env -i HOME="$home" "$home/bin/$name$exe" $VERSION_ARGS 2>&1) || ran=$?
      said=${said//::/: :} # no workflow command from the program's output
      said=${said:0:2000}
      [ "$ran" = 0 ] || err "install: $name $VERSION_ARGS failed: $said"
      re=${TAG//./\\.}
      [[ $said =~ (^|[^0-9A-Za-z.+-])$re($|[^0-9A-Za-z.+-]) ]] || err "install: $name $VERSION_ARGS says '$said', which does not name $TAG"
      echo "$name $VERSION_ARGS names $TAG" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
    fi
    echo "installed $p@$TAG from an empty home, with no token" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
  done < <(jq -r '.[]' <<<"${PACKAGES:?}")
  ;;
fetch)
  held
  home=$(mktemp -d)
  got=$(cd "$home" && clean "$home" mod download -json "$MODULE@$TAG") || true
  [ -n "$got" ] || err "fetch: go mod download $MODULE@$TAG through $proxy said nothing"
  e=$(jq -r '.Error // empty' <<<"$got")
  [ -z "$e" ] || err "fetch: go mod download $MODULE@$TAG through $proxy: $e"
  v=$(jq -r '.Version // empty' <<<"$got")
  [ "$v" = "$TAG" ] || err "fetch: $proxy gave $MODULE at '$v', not $TAG"
  zip=$(jq -r '.Zip // empty' <<<"$got")
  [ -n "$zip" ] && [ -f "$zip" ] || err "fetch: $proxy gave no zip of $MODULE@$TAG"
  echo "$MODULE@$TAG is on $proxy, held to $sumdb" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
  curl -fsS --retry "$retries" --retry-delay "$delay" --retry-all-errors -o /dev/null "$site/$MODULE@$TAG" ||
    err "fetch: $site/$MODULE@$TAG did not answer after $retries retries"
  echo "$site answers for $MODULE@$TAG" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
  ;;
*)
  err "module-live.sh: the step '$step' is not settings, install or fetch"
  ;;
esac
