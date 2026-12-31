# shellcheck shell=bash
# The MinGW that builds go-release.yml's windows_amd64 cgo row on Linux, sourced by release-settings.sh,
# release-cgo.sh, release-container.sh and engine-check.sh. go-lib/mingw.txt names it.
# Its page: docs/go-release.md, "A Windows row built on Linux".
#
# The script that sources it sources lib.sh first, and has a function refuse, which prints its message
# after the script's own first words and exits 1.

# mingw_read reads go-lib/mingw.txt: the container image, the date of Debian's archive, the date of its
# security archive when the file names one, the packages, each "<sha256> <path>", and the sha256 of the file
# itself. A path under pool/updates/ is the security archive's, any other the main one's, and the first needs
# that archive's date. A line it does not know is refused, and nothing is taken from the file then.
# shellcheck disable=SC2034 # the scripts that source this file read them
mingw_read() {
  local file line sha='[0-9a-f]{64}' name='[a-z0-9][a-z0-9.+-]*'
  file=$(dirname "${BASH_SOURCE[0]}")/mingw.txt
  mingw_image='' mingw_snapshot='' mingw_security_snapshot='' mingw_packages=()
  [ -f "$file" ] || refuse "go-lib/mingw.txt is not there"
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in '' | '#'*) continue ;; esac
    if [ -z "$mingw_image" ] && [[ $line =~ ^image\ ([a-z0-9]+([._-][a-z0-9]+)*:[A-Za-z0-9_.-]+@sha256:$sha)$ ]]; then
      mingw_image=${BASH_REMATCH[1]}
    elif [ -z "$mingw_snapshot" ] && [[ $line =~ ^snapshot\ ([0-9]{8}T[0-9]{6}Z)$ ]]; then
      mingw_snapshot=${BASH_REMATCH[1]}
    elif [ -z "$mingw_security_snapshot" ] && [[ $line =~ ^security-snapshot\ ([0-9]{8}T[0-9]{6}Z)$ ]]; then
      mingw_security_snapshot=${BASH_REMATCH[1]}
    elif [[ $line =~ ^package\ ($sha\ pool/(updates/)?main/$name/$name/${name}_[A-Za-z0-9.+~-]+_(amd64|all)\.deb)$ ]]; then
      mingw_packages+=("${BASH_REMATCH[1]}")
    else
      refuse "go-lib/mingw.txt holds a line that is no image, snapshot or package, or a second image or snapshot: '$line'"
    fi
  done <"$file"
  [ -n "$mingw_image" ] && [ -n "$mingw_snapshot" ] && [ "${#mingw_packages[@]}" -gt 0 ] ||
    refuse "go-lib/mingw.txt lacks its image, its snapshot or its packages"
  [ -n "$mingw_security_snapshot" ] || [[ " ${mingw_packages[*]} " != *" pool/updates/"* ]] ||
    refuse "go-lib/mingw.txt names a package of the security archive and no security-snapshot, the date to ask that archive by"
  mingw_sum=$(sha256_of "$file") || refuse "go-lib/mingw.txt has no sha256"
}

sha256_of() { # $1 a file
  if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1"; else shasum -a 256 <"$1"; fi | cut -d' ' -f1
}

# mingw_download fetches each package into a folder and holds it to its sha256: from deb.debian.org, then
# from snapshot.debian.org, which keeps what the first no longer has, each in the archive the package's path is
# of and in no other. Three rounds at most, and 3 minutes for all the packages together. A file with another sha256 ends it at once, and no other version is ever taken.
mingw_download() { # $1 the folder
  local entry sum path file site got left round started=$SECONDS
  local sites
  for entry in "${mingw_packages[@]}"; do
    sum=${entry%% *} path=${entry#* }
    case $path in
    pool/updates/*) sites=(https://deb.debian.org/debian-security "https://snapshot.debian.org/archive/debian-security/$mingw_security_snapshot") ;;
    *) sites=(https://deb.debian.org/debian "https://snapshot.debian.org/archive/debian/$mingw_snapshot") ;;
    esac
    file=$1/${path##*/}
    got=
    for round in 1 2 3; do
      for site in "${sites[@]}"; do
        left=$((180 - (SECONDS - started)))
        [ "$left" -gt 0 ] || break 2
        [ "$left" -le 60 ] || left=60
        if curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time "$left" \
          -o "$file" "$site/${path//+/%2B}"; then
          got=$site
          break 2
        fi
      done
      [ "$round" = 3 ] || sleep 5
    done
    [ -n "$got" ] ||
      refuse "neither deb.debian.org nor snapshot.debian.org gave $path, in three rounds or 3 minutes: nothing is built. Run it again later"
    [ "$(sha256_of "$file")" = "$sum" ] ||
      refuse "$got gave ${path##*/} with the sha256 $(sha256_of "$file"), not $sum, which go-lib/mingw.txt holds it to: nothing is installed"
    echo "mingw: ${path##*/}, held to its sha256, from $got"
  done
}

# mingw_programs reads each Windows x64 file under a folder with the runner's own objdump, which the build
# cannot have changed, and is red unless
#   - one of them at least is a program, not a DLL;
#   - a DLL of MinGW's own that one of them asks for lies beside it: no Windows has these three;
#   - each program's header asks for the protections in $protections.
# No file is run here, and no other DLL is judged.
mingw_programs() { # $1 the folder
  local f shown said chars bits dll beside missing p programs=0
  local protections=(0x0020:HIGH_ENTROPY_VA 0x0040:DYNAMIC_BASE 0x0100:NX_COMPAT)
  [ -d "$1" ] || refuse "engine-path '$1' is not a folder: engine-command left no Windows program"
  command -v objdump >/dev/null 2>&1 || refuse "no objdump on the runner, to read the Windows program with"
  while IFS= read -r -d '' f; do
    [ "$(head -c 2 "$f" | tr -d '\0')" = MZ ] || continue
    shown=${f#"$PWD/"}
    said=$(LC_ALL=C objdump -p "$f") || refuse "objdump cannot read $shown, which starts as a Windows program does"
    case $said in
    *'file format pei-x86-64'*) ;;
    *) echo "mingw: $shown is no Windows x64 file"; continue ;;
    esac
    while IFS= read -r dll; do
      case $(tr '[:upper:]' '[:lower:]' <<<"$dll") in
      libstdc++-6.dll | libgcc_s_seh-1.dll | libwinpthread-1.dll) ;;
      *) continue ;;
      esac
      beside=$(find "$(dirname "$f")" -maxdepth 1 -type f -iname "$dll")
      [ -n "$beside" ] ||
        bad "go-release: engine ${TARGET:-?}: $shown asks for $dll, which no Windows has and which does not lie beside it: link with -static, or put the DLL there"
    done < <(sed -n 's/^[[:space:]]*DLL Name: //p' <<<"$said" | tr -d '\r')
    chars=$(sed -n 's/^Characteristics \(0x[0-9a-f]*\).*/\1/p' <<<"$said")
    bits=$(sed -n 's/^DllCharacteristics[[:space:]]*\([0-9a-f]*\).*/0x\1/p' <<<"$said")
    [[ $chars =~ ^0x[0-9a-f]+$ && $bits =~ ^0x[0-9a-f]+$ ]] || refuse "objdump shows no header of $shown"
    [ $((chars & 0x2000)) = 0 ] || continue
    programs=$((programs + 1))
    missing=
    for p in "${protections[@]}"; do
      [ $((bits & ${p%%:*})) != 0 ] || missing="$missing ${p#*:}"
    done
    if [ -n "$missing" ]; then
      bad "go-release: engine ${TARGET:-?}: $shown is linked without$missing: take the flag that turns it off out of engine-command's linker flags"
    else
      echo "mingw: $shown is a Windows x64 program, with HIGH_ENTROPY_VA, DYNAMIC_BASE and NX_COMPAT"
    fi
  done < <(find -L "$1" -type f -print0)
  [ "$programs" -gt 0 ] || refuse "engine-path holds no Windows x64 program: engine-command sets GOOS=windows, GOARCH=amd64 and CC itself"
}
