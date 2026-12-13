#!/usr/bin/env bash
# release-settings: go-release.yml's settings, refused before anything runs, and its plan: the run
# object the jobs' if: reads, the matrices of engine, install and os, and the paths build uploads.
# Its page: docs/go-release.md.
#
# In (environment): TAG (empty on a dry run); DRY_RUN (true or false), REF_TYPE, REF_NAME, GIT_SHA (a dry run: on main); NOTES_DIR; GO_VERSION_FILE; NODE_VERSION; ENGINE_TARGETS (JSON list of
# {target, os}), ENGINE_COMMAND, ENGINE_PATH; BUILD_COMMAND; DIST, ASSETS (one glob a line, inside
# DIST), CHECKSUMS (a file name inside DIST); INSTALL (JSON list of {os, archive}, an archive holding
# {version} for the tag without its v), INSTALL_COMMAND, INSTALL_DIGEST (JSON list of install's runners);
# OS (JSON list of runner labels), OS_COMMAND, OS_TIMEOUT_MINUTES; PRIVATE_MODULES (JSON list of
# repository names), VISIBILITY (the repository's: private-modules needs private).
# Out: run={"modules", "engine", "install", "os", "digest"}, engine, install (each row with archive filled
# and digest true for a runner install-digest names) and os (each a matrix's include list), and
# upload (the paths build uploads, one a line) to $GITHUB_OUTPUT; one line saying what runs; exit 1
# on a setting it refuses.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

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

jq -e --arg l "$label" 'type == "array" and all(.[]; type == "object" and ((keys - ["cgo"]) == ["os", "target"])
  and ((has("cgo") | not) or (.cgo | type == "boolean"))
  and (.target | type == "string" and test("^[a-z0-9_]+$")) and (.os | type == "string" and test($l)))
  and ([.[].target] | length == (unique | length))' >/dev/null 2>&1 <<<"${ENGINE_TARGETS:-}" ||
  refuse "engine-targets is not a JSON list of {\"target\": \"<os>_<arch>\", \"os\": \"<runner>\", \"cgo\": <true or false, optional>}, each target once"
engines=$(jq length <<<"$ENGINE_TARGETS")
if [ "$engines" -gt 0 ]; then
  [ -n "${ENGINE_COMMAND//[[:space:]]/}" ] || refuse "engine-targets names targets but engine-command is empty"
  inside "${ENGINE_PATH:-}" || refuse "engine-path is not a folder inside the repository"
fi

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

jq -e --arg l "$label" 'type == "array" and all(.[]; type == "string" and test($l) and (test("^\\.+$") | not)) and (length == (unique | length))' \
  >/dev/null 2>&1 <<<"${PRIVATE_MODULES:-}" ||
  refuse "private-modules is not a JSON list of repository names, each once"
modules=$(jq length <<<"$PRIVATE_MODULES")
# The modules job uploads their source as a run artifact, which a public repository's run serves to anyone.
[ "$modules" -eq 0 ] || [ "${VISIBILITY:-}" = private ] ||
  refuse "private-modules is set, but the repository is '${VISIBILITY:-}', not private: the modules' copy is a run artifact, and a public repository's run serves its artifacts to anyone"

engine=$(jq -c '[.[] as $t | ("build", "rebuild") | {pass: ., target: $t.target, os: $t.os, cgo: ($t.cgo // false)}]' <<<"$ENGINE_TARGETS")
# {version} is the tag without its v, as GoReleaser's .Version names it in an archive's name.
install=$(jq -c --arg v "$version" --argjson d "$INSTALL_DIGEST" \
  '[.[] | {os, archive: (.archive | gsub("\\{version\\}"; $v)), digest: (.os as $o | $d | index($o) != null)}]' <<<"$INSTALL")
os=$(jq -c '[.[] | {os: .}]' <<<"$OS")
run=$(jq -n -c --argjson m "$modules" --argjson e "$engines" --argjson i "$installs" --argjson o "$oses" --argjson g "$digests" \
  '{modules: ($m > 0), engine: ($e > 0), install: ($i > 0), os: ($o > 0), digest: ($g > 0)}')
out run "$run"
out engine "$engine"
out install "$install"
out os "$os"
# upload: one path a line, as upload-artifact's path reads it
{
  echo "upload<<RELEASE_UPLOAD_EOF"
  for g in "${globs[@]}"; do echo "$DIST/$g"; done
  echo "$DIST/$CHECKSUMS"
  echo "RELEASE_UPLOAD_EOF"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "release-settings: ${TAG:-a dry run}; private modules $(jq -r 'if length > 0 then join(" ") else "none" end' <<<"$PRIVATE_MODULES"); engine $(jq -r 'if length > 0 then [.[].target] | join(" ") else "off" end' <<<"$ENGINE_TARGETS"); install $(jq -r 'if length > 0 then [.[].os] | join(" ") else "off" end' <<<"$INSTALL"); install digest $(jq -r 'if length > 0 then join(" ") else "off" end' <<<"$INSTALL_DIGEST"); os $(jq -r 'if length > 0 then join(" ") else "off" end' <<<"$OS"); assets ${globs[*]} and $CHECKSUMS in $DIST"
