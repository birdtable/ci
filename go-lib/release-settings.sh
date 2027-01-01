#!/usr/bin/env bash
# release-settings: go-release.yml's settings, refused before anything runs, and its plan: the run
# object the jobs' if: reads, the matrices of engine, install and os, and the paths build uploads.
# Its page: docs/go-release.md.
#
# In (environment): TAG (empty on a dry run); DRY_RUN (true or false), REF_TYPE, REF_NAME, GIT_SHA (a dry run: on main); NOTES_DIR; GO_VERSION_FILE; NODE_VERSION; ENGINE_TARGETS (JSON list of
# {target, os, cgo, rebuild}), ENGINE_COMMAND, ENGINE_PATH, ENGINE_IMAGE (an image@sha256 digest, or empty), SYSTEM_PACKAGES; BUILD_COMMAND; DIST, ASSETS (one glob a line, inside
# DIST), CHECKSUMS (a file name inside DIST); INSTALL (JSON list of {os, archive}, an archive holding
# {version} for the tag without its v), INSTALL_COMMAND, INSTALL_DIGEST (JSON list of install's runners);
# OS (JSON list of runner labels), OS_COMMAND, OS_TIMEOUT_MINUTES; PRIVATE_MODULES (JSON list of
# repository names), VISIBILITY (the repository's: private-modules needs private, attest public); ATTEST
# (true or false: the release's files are to be signed).
# Out: run={"modules", "engine", "start", "install", "os", "digest"}, engine (a row for each pass of each target; a target
# built once has its build row alone, with "once": true; the build row of a windows_* target whose runner is not
# a windows-* one has "elsewhere": true), start (in a dry run, a row for each of those), install (each row with archive filled
# and digest true for a runner install-digest names; both with the row's slot) and os (each a matrix's
# include list), and upload (the paths build uploads, one a line) to $GITHUB_OUTPUT; one line saying what runs; exit 1
# on a setting it refuses.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=go-lib/mingw.sh
. "$(dirname "${BASH_SOURCE[0]}")/mingw.sh"

refuse() { red "go-release: refused: $*"; }

# inside says whether $1 is a relative path that stays inside the repository.
inside() {
  [ -n "$1" ] && [[ $1 != /* ]] && ! [[ $1 =~ (^|/)\.\.(/|$) ]]
}
label='^[A-Za-z0-9_.-]+$'

# A dry run builds main's head and publishes nothing: no tag, and only on main.
case ${DRY_RUN:-false} in
true)
  [ -z "${TAG:-}" ] || refuse "dry-run is set with the tag '$TAG': a dry run has no tag"
  [ "${REF_TYPE:-}" = branch ] && [ "${REF_NAME:-}" = main ] ||
    refuse "dry-run runs on main alone, not on ${REF_TYPE:-no ref} '${REF_NAME:-}'"
  [[ ${GIT_SHA:-} =~ ^[0-9a-f]{40}$ ]] || refuse "dry-run has no commit: GIT_SHA is '${GIT_SHA:-}'"
  version=0.0.0-dry.${GIT_SHA:0:7}
  ;;
false)
  [[ ${TAG:-} =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?(-ci-test(\.[0-9]+)?)?$ ]] ||
    refuse "tag '${TAG:-}' is not vX.Y.Z or vX.Y.Z-rc.N, with -ci-test or -ci-test.N for a test tag"
  version=${TAG#v}
  ;;
*) refuse "dry-run is '${DRY_RUN}', not true or false" ;;
esac
inside "${NOTES_DIR:-}" || refuse "notes-dir is not a folder inside the repository"
inside "${GO_VERSION_FILE:-}" || refuse "go-version-file is not a file inside the repository"
[ -z "${NODE_VERSION:-}" ] || [[ $NODE_VERSION =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] ||
  refuse "node-version is not empty or a Node version such as 24"
[ -n "${BUILD_COMMAND//[[:space:]]/}" ] || refuse "build-command is empty: name the command that builds the release into dist"

jq -e --arg l "$label" 'type == "array" and all(.[]; type == "object" and ((keys - ["cgo", "rebuild"]) == ["os", "target"])
  and ((has("cgo") | not) or (.cgo | type == "boolean"))
  and (.target | type == "string" and test("^[a-z0-9_]+$")) and (.os | type == "string" and test($l)))
  and ([.[].target] | length == (unique | length))' >/dev/null 2>&1 <<<"${ENGINE_TARGETS:-}" ||
  refuse "engine-targets is not a JSON list of {\"target\": \"<os>_<arch>\", \"os\": \"<runner>\", \"cgo\": <true or false, optional>, \"rebuild\": <\"always\" or \"dry-run\", optional>}, each target once"
engines=$(jq length <<<"$ENGINE_TARGETS")
# rebuild: "always", the default, builds the row twice in every run; "dry-run" builds it a second time in a dry run alone.
bad=$(jq -r '[.[] | select(has("rebuild") and .rebuild != "always" and .rebuild != "dry-run") | "\(.target) is \(.rebuild | tojson)"] | .[0] // ""' <<<"$ENGINE_TARGETS")
[ -z "$bad" ] || refuse "engine-targets: the rebuild of $bad, not \"always\" or \"dry-run\""
bad=$(jq -r '[.[] | select(.rebuild == "dry-run" and (.target | test("^(darwin|windows)_") | not)) | .target] | join(" ")' <<<"$ENGINE_TARGETS")
[ -z "$bad" ] || refuse "engine-targets: \"rebuild\": \"dry-run\" is for darwin_* and windows_* rows alone, not $bad: any other row is built twice in every run"
# Each engine leg gives its artifacts' digests in a slot of its own, and go-release.yml declares 16, two a target.
[ "$engines" -le 8 ] || refuse "engine-targets names $engines targets: 8 at most, the digests go-release.yml has an output for"
if [ "$engines" -gt 0 ]; then
  [ -n "${ENGINE_COMMAND//[[:space:]]/}" ] || refuse "engine-targets names targets but engine-command is empty"
  inside "${ENGINE_PATH:-}" || refuse "engine-path is not a folder inside the repository"
fi

# engine-image: the container a linux_* engine row builds in, named by its digest so both passes
# take the same bytes (a tag can move between them); empty builds on the runner, as before.
image_re='^[a-z0-9]+([._-][a-z0-9]+)*(/[a-z0-9]+([._-][a-z0-9]+)*)*(:[A-Za-z0-9_][A-Za-z0-9_.-]{0,127})?@sha256:[0-9a-f]{64}$'
[ -z "${ENGINE_IMAGE:-}" ] || [[ $ENGINE_IMAGE =~ $image_re ]] ||
  refuse "engine-image '$ENGINE_IMAGE' is not an image named by its digest (<name>[:<tag>]@sha256:<64 hex>), or empty for the runner's own toolchain"

# system-packages: Debian package names, with =version or without, as setup-go-lib reads them.
read -r -a system_packages <<<"$(printf '%s' "${SYSTEM_PACKAGES:-}" | tr '\n\t' '  ')"
for p in ${system_packages[@]+"${system_packages[@]}"}; do
  [[ $p =~ ^[a-z0-9][a-z0-9+.-]*[a-z0-9+.](=[A-Za-z0-9]([A-Za-z0-9.+~:-]*[A-Za-z0-9.+~:])?)?$ ]] ||
    refuse "system-packages holds '$p', which is not a Debian package name, with =version or without"
done

# The cgo-* settings reach $GITHUB_ENV: one line each.
for v in CGO_GOFLAGS CGO_CFLAGS CGO_LDFLAGS CGO_LDFLAGS_DARWIN CGO_LDFLAGS_WINDOWS; do
  [[ ${!v:-} != *$'\n'* ]] || refuse "$(tr 'A-Z_' 'a-z-' <<<"$v") holds a newline: it is one line of flags"
done
[[ ${SOURCE_DATE_EPOCH_IN:-} =~ ^([0-9]{1,12})?$ ]] || refuse "source-date-epoch is not empty or seconds since 1970"

inside "${DIST:-}" || refuse "dist is not a folder inside the repository"
[[ ${CHECKSUMS:-} =~ ^[A-Za-z0-9_.-]+$ ]] || refuse "checksums is not a file name inside dist"
globs=()
while IFS= read -r g || [ -n "$g" ]; do
  g=${g#"${g%%[![:space:]]*}"}
  g=${g%"${g##*[![:space:]]}"}
  [ -n "$g" ] || continue
  [[ $g =~ ^[A-Za-z0-9_.*?-]+$ ]] || refuse "assets: '$g' is not a file name or glob inside dist"
  globs+=("$g")
done <<<"${ASSETS:-}"
[ "${#globs[@]}" -gt 0 ] || refuse "assets names no file: give one glob a line, such as *.tar.gz"

jq -e --arg l "$label" 'type == "array" and all(.[]; type == "object" and (keys == ["archive", "os"])
  and (.os | type == "string" and test($l)) and (.archive | type == "string" and test("^([A-Za-z0-9_.-]|\\{version\\})+$")))' \
  >/dev/null 2>&1 <<<"${INSTALL:-}" ||
  refuse "install is not a JSON list of {\"os\": \"<runner>\", \"archive\": \"<name>\"}, a name of [A-Za-z0-9_.-] and {version}"
installs=$(jq length <<<"$INSTALL")
[ "$installs" -eq 0 ] || [ -n "${INSTALL_COMMAND//[[:space:]]/}" ] || refuse "install names runners but install-command is empty"
# install-digest: runners of install, each with one row there, two or more, whose digests check compares.
jq -e --arg l "$label" 'type == "array" and all(.[]; type == "string" and test($l)) and (length == (unique | length))' \
  >/dev/null 2>&1 <<<"${INSTALL_DIGEST:-}" ||
  refuse "install-digest is not a JSON list of runner labels, each once"
digests=$(jq length <<<"$INSTALL_DIGEST")
if [ "$digests" -gt 0 ]; then
  [ "$digests" -ge 2 ] || refuse "install-digest names one runner: name two or more, whose install digests check compares"
  [ "$digests" -le 8 ] || refuse "install-digest names $digests runners: 8 at most, the digests go-release.yml has an output for"
  while IFS= read -r r; do
    [ "$(jq --arg r "$r" '[.[] | select(.os == $r)] | length' <<<"$INSTALL")" = 1 ] ||
      refuse "install-digest names $r, which is not the os of exactly one row of install"
  done < <(jq -r '.[]' <<<"$INSTALL_DIGEST")
fi

jq -e --arg l "$label" 'type == "array" and all(.[]; type == "string" and test($l))' >/dev/null 2>&1 <<<"${OS:-}" ||
  refuse "os is not a JSON list of runner labels"
oses=$(jq length <<<"$OS")
[ "$oses" -eq 0 ] || [ -n "${OS_COMMAND//[[:space:]]/}" ] || refuse "os names runners but os-command is empty"
[[ ${OS_TIMEOUT_MINUTES:-} =~ ^[1-9][0-9]{0,2}$ ]] || refuse "os-timeout-minutes is not a number of minutes from 1 to 999"

why=$(private_modules_refusal "${PRIVATE_MODULES:-}") || refuse "$why"
modules=$(jq length <<<"$PRIVATE_MODULES")
# attest: a public repository's signature is checked by anyone from GitHub's public record of them. In
# any other repository it is refused, in a dry run too, so that no tag is the first to say so.
case ${ATTEST:-false} in
true)
  [ "${VISIBILITY:-}" = public ] ||
    refuse "attest is set, but the repository is '${VISIBILITY:-}', not public: only a public repository's release is signed"
  ;;
false) ;;
*) refuse "attest is '$ATTEST', not true or false" ;;
esac
# The modules job uploads their source as a run artifact, which a public repository's run serves to anyone.
[ "$modules" -eq 0 ] || [ "${VISIBILITY:-}" = private ] ||
  refuse "private-modules is set, but the repository is '${VISIBILITY:-}', not private: the modules' copy is a run artifact, and a public repository's run serves its artifacts to anyone"

# A windows_amd64 cgo row on a hosted Ubuntu runner builds there with MinGW, in go-lib/mingw.txt's image. The
# -arm labels and ubuntu-slim, which has no Docker, are not among them: release-cgo.sh refuses such a row.
mingw_row='(.target == "windows_amd64" and .cgo == true and (.os | test("^ubuntu-(latest|[0-9]{2}\\.[0-9]{2})$")))'
mingw_image=
mingw_os=$(jq -r "[.[] | select($mingw_row) | .os] | .[0] // \"\"" <<<"$ENGINE_TARGETS")
[ -z "$mingw_os" ] || mingw_read

# container: engine-image for a linux_* row, MinGW's image for a row built with it on Linux, and empty for any
# other row or a linux_* one with engine-image empty. slot: the
# job output slot-<n> in which the row gives its artifacts' digests, one a row; in install a runner
# install-digest names has one, and any other row 0.
# once: whether a row is built once is decided here alone: its rebuild is "dry-run", and this is no dry run. Its
# build row then says so to every job that reads the matrix, and its rebuild row is dropped: that slot stays empty.
# elsewhere: whether a windows_* target is built on a runner that cannot start it is decided here alone too, by the
# runner's label. A dry run starts what the build row made in the job start; on a tag, check says it was not started.
engine=$(jq -c --arg image "${ENGINE_IMAGE:-}" --arg mingw "$mingw_image" --argjson dry "${DRY_RUN:-false}" '[.[] as $t | ("build", "rebuild") | {pass: ., target: $t.target, os: $t.os, cgo: ($t.cgo // false),
  container: (if ($t.target | startswith("linux_")) then $image elif ($t | '"$mingw_row"') then $mingw else "" end), once: ($t.rebuild == "dry-run" and ($dry | not)),
  elsewhere: (. == "build" and ($t.target | startswith("windows_")) and ($t.os | startswith("windows-") | not))}]
  | to_entries | map(.value + {slot: (.key + 1)}) | map(select((.once and .pass == "rebuild") | not) | if .once then . else del(.once) end
  | if .elsewhere then . else del(.elsewhere) end)' <<<"$ENGINE_TARGETS")
once=$(jq -r '[.[] | select(.once) | .target] | join(" ")' <<<"$engine")
start=$(jq -c --argjson dry "${DRY_RUN:-false}" '[.[] | select($dry and .elsewhere) | {target}]' <<<"$engine")
started=$(jq -r '[.[].target] | join(" ")' <<<"$start")
# {version} is the tag without its v, as GoReleaser's .Version names it in an archive's name.
install=$(jq -c --arg v "$version" --argjson d "$INSTALL_DIGEST" \
  '[.[] | {os, archive: (.archive | gsub("\\{version\\}"; $v)), digest: (.os as $o | $d | index($o) != null)}]
  | [foreach .[] as $r (0; if $r.digest then . + 1 else . end; $r + {slot: (if $r.digest then . else 0 end)})]' <<<"$INSTALL")
os=$(jq -c '[.[] | {os: .}]' <<<"$OS")
run=$(jq -n -c --argjson m "$modules" --argjson e "$engines" --argjson s "$start" --argjson i "$installs" --argjson o "$oses" --argjson g "$digests" \
  '{modules: ($m > 0), engine: ($e > 0), start: ($s != []), install: ($i > 0), os: ($o > 0), digest: ($g > 0)}')
out run "$run"
out engine "$engine"
out start "$start"
out install "$install"
out os "$os"
# upload: one path a line, as upload-artifact's path reads it
{
  echo "upload<<RELEASE_UPLOAD_EOF"
  for g in "${globs[@]}"; do echo "$DIST/$g"; done
  echo "$DIST/$CHECKSUMS"
  echo "RELEASE_UPLOAD_EOF"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "release-settings: ${TAG:-a dry run}; private modules $(jq -r 'if length > 0 then join(" ") else "none" end' <<<"$PRIVATE_MODULES"); engine $(jq -r 'if length > 0 then [.[].target] | join(" ") else "off" end' <<<"$ENGINE_TARGETS"); install $(jq -r 'if length > 0 then [.[].os] | join(" ") else "off" end' <<<"$INSTALL"); install digest $(jq -r 'if length > 0 then join(" ") else "off" end' <<<"$INSTALL_DIGEST"); os $(jq -r 'if length > 0 then join(" ") else "off" end' <<<"$OS"); assets ${globs[*]} and $CHECKSUMS in $DIST; engine image ${ENGINE_IMAGE:-off}${mingw_os:+; windows_amd64 built on Linux ($mingw_os) in $mingw_image}${once:+; engine built once: $once}${started:+; the job start takes: $started}"
