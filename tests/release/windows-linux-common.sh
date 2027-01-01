# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The windows-linux cases: release-container.sh for a windows_amd64 row, over a copy of go-lib whose mingw.txt
# names two small packages, with curl, docker, go, dpkg, apt-get, the compilers, setpriv and objdump stubbed.
# docker's stub runs the script that the container would run as root, with the variables the container is
# given and no other, so what that script does is seen here and not read off its text.
image='buildpack-deps:trixie@sha256:0000000000000000000000000000000000000000000000000000000000000001'
runs=0

sum_of() { # the sha256 of stdin
  if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d' ' -f1
}

windows_linux() { # makes the copy and the stubs, and points CI, which each case makes its own, at the copy
  local p
  mkdir -p "$out_dir/birdtable-ci" "$out_dir/shown"
  cp -R "$CI/go-lib" "$CI/actions" "$out_dir/birdtable-ci/"
  CI=$out_dir/birdtable-ci
  {
    echo "# two packages"
    echo "image $image"
    echo "snapshot 20260102T030405Z"
    for p in gcc-mingw_14.2.0-19+27_amd64.deb mingw-common_12.0.0-5_all.deb; do
      echo "package $(echo "the bytes of $p" | sum_of) pool/main/m/mingw-w64/$p"
    done
  } >"$CI/go-lib/mingw.txt"
  stub_cmd go 'echo "$RUNNER_TEMP/$2"'
  stub_cmd sleep 'echo "sleep $1"'
  stub_cmd dpkg 'echo "dpkg $*"'
  stub_cmd apt-get 'echo "apt-get $*"'
  stub_cmd setpriv 'while [[ $1 == --* ]]; do shift; done
exec "$@"'
  stub_cmd objdump 'cat "$RUNNER_TEMP/shown/$(basename "$2")"'
  stub_cmd docker 'case $1 in
image) echo "sha256:feed linux/amd64" ;;
run)
  shift
  echo "docker run"
  vars=()
  while [ "$#" -gt 0 ]; do
    case $1 in
    --rm) shift ;;
    --pull) shift 2 ;;
    -w) cd "$2" || exit 1; shift 2 ;;
    -v) echo "mount: $2"; shift 2 ;;
    -e)
      case $2 in *=*) var=$2 ;; *) var="$2=${!2-}" ;; esac
      echo "in: $var"
      case $var in
      PATH=*) ;;
      HOME=* | GOCACHE=*) vars+=("${var%%=*}=$RUNNER_TEMP/in/${var%%=*}") ;;
      *) vars+=("$var") ;;
      esac
      shift 2 ;;
    *) break ;;
    esac
  done
  echo "image: $1"
  shift
  exec env -i "PATH=$PATH" "${vars[@]}" "$@" ;;
esac'
  servers 'the bytes of' none
  compilers posix '#define _UCRT'
  shown app.exe 0x26 00008160 KERNEL32.dll api-ms-win-crt-heap-l1-1-0.dll
}

servers() { # $1 the first words of each package's bytes, $2 a pattern of the addresses that do not answer
  stub_cmd curl 'while [ "$#" -gt 1 ]; do [ "$1" != -o ] || to=$2; shift; done
echo "curl $1"
case $1 in '"$2"') exit 22 ;; esac
name=${1##*/}
echo "'"$1"' ${name//%2B/+}" >"$to"'
}

compilers() { # $1 the thread model, $2 the line that tells the C library
  local cc
  for cc in gcc g++; do
    stub_cmd "x86_64-w64-mingw32ucrt-$cc" 'case $* in
-v) echo "Thread model: '"$1"'" >&2 ;;
*-dM*) printf "%s\n" "#define __MINGW32__ 1" "'"$2"' " ;;
--version) echo "MinGW 14.2.0" ;;
esac'
  done
}

shown() { # what objdump says of $1, a file name: $2 Characteristics, $3 DllCharacteristics, $4... the DLLs it asks for
  local dll
  {
    printf '\n%s:     file format %s\n\n' "$1" "${format:-pei-x86-64}"
    printf 'Characteristics %s\n\texecutable\n\nMagic\t\t\t020b\t(PE32+)\nDllCharacteristics\t%s\n' "$2" "$3"
    for dll in "${@:4}"; do printf '\tDLL Name: %s\n\tvma:  Hint/Ord Member-Name Bound-To\n' "$dll"; done
  } >"$out_dir/shown/$1"
}

built() { # an engine-command that leaves these files in engine-path, each starting as a Windows program does
  local f said=:
  for f in "$@"; do said="$said; mkdir -p \"\$(dirname .tools/engine/$f)\"; printf MZ >.tools/engine/$f"; done
  printf '%s' "$said"
}

container() { # $@ NAME=value over a windows_amd64 row's own, on a tag, in a checkout of its own
  runs=$((runs + 1))
  mkdir -p "$work/$runs"
  run go-lib/release-container.sh TARGET=windows_amd64 CGO=true RUNNER_OS=Linux ENGINE_IMAGE="$image" \
    ENGINE_PATH=.tools/engine ENGINE_COMMAND="$(built windows/app.exe)" WORKSPACE="$work/$runs" VERSION=1.2.3 DRY_RUN= SYSTEM_PACKAGES= "$@"
}
