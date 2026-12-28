#!/usr/bin/env bash
# release-plan: go-release-proof.yml's settings, refused before anything runs, and its plan: the run
# object the tag checks' if: reads, and the build targets. Its page: docs/go-release-proof.md.
#
# In (environment): OS_PROOF (require, report or off), OS (JSON list of runners), OS_PROOF_PATHS (JSON
# list of workflow files), BUILD_TARGETS (JSON list of GOOS/GOARCH), API (true or false), API_NEXT (empty, or a tag such as v0.8.0 or tools/v0.8.0), MODULES
# (JSON list of module folders), EXTRA_CHECKS (the extra-checks list; a system an entry names is one of OS),
# PREPARE and CLEANUP (paths of scripts the extra-check jobs run before and after, inside the repository),
# NODE_VERSION and NODE_VERSION_FILE (the Node set up before prepare: one or neither, lib.sh's node_refusal),
# EXTRA_CHECKS_HISTORY (true or false: the extra-check jobs take the whole history and its tags),
# PRIVATE_MODULES (JSON list, empty for none).
# Out: run={"modules": <private-modules names any>, "build-matrix": <any target>, "api": <api>, "extra-check": <any entry>}, targets=[{"target": ...}],
# depth (0 when EXTRA_CHECKS_HISTORY is true, else 1: the extra-check jobs' fetch-depth), version (TAG,
# which is empty or vX.Y.Z or vX.Y.Z-rc.N, with a module's folder before it or none: the whole tag is
# the VERSION the extra-check tasks get)
# and extra=[{task, runner, minutes, job-minutes}] to
# $GITHUB_OUTPUT, one line saying what runs, and exit 1 on a setting it refuses.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "go-release-proof: refused: $*"; }

case ${OS_PROOF:-report} in require | report | off) ;; *) refuse "os-proof is not one of require report off" ;; esac
case ${API:-true} in true | false) ;; *) refuse "api is not true or false" ;; esac
[[ ${API_NEXT:-} =~ ^(([A-Za-z0-9._-]+/)*v[0-9]+\.[0-9]+\.[0-9]+)?$ ]] || refuse "api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0"
case ${EXTRA_CHECKS_HISTORY:-false} in true | false) ;; *) refuse "extra-checks-history is not true or false" ;; esac
# A module in a folder is tagged <folder>/vX.Y.Z. No folder part is . or .., and no leading dash: the callers' tasks get the value.
[[ -z ${TAG:-} || ($TAG =~ ^([A-Za-z0-9._-]+/)*v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ && ! $TAG =~ (^-|(^|/)\.\.?/)) ]] || refuse "tag is not empty, vX.Y.Z or vX.Y.Z-rc.N, with a module's folder before it or none, as tools/v0.8.0"
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and test("^[A-Za-z0-9_.-]+$"))' >/dev/null 2>&1 <<<"${OS:-}" ||
  refuse "os is not a JSON list of runner labels"
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and test("^\\.github/workflows/[A-Za-z0-9_.-]+\\.ya?ml$"))' >/dev/null 2>&1 <<<"${OS_PROOF_PATHS:-}" ||
  refuse "os-proof-paths is not a JSON list of files under .github/workflows"
jq -e 'type == "array" and all(.[]; type == "string" and test("^[a-z0-9]+/[a-z0-9]+$"))' >/dev/null 2>&1 <<<"${BUILD_TARGETS:-}" ||
  refuse "build-targets is not a JSON list of GOOS/GOARCH"
# modules-from is resolved later, by resolve-modules.sh, in the checkout of the tag's commit: this step
# runs before that checkout, in a workspace with no files. Here only the both-set refusal.
if [ -n "${MODULES_FROM:-}" ]; then
  [ -z "${MODULES:-}" ] || refuse "modules and modules-from are both set: set one"
  MODULES='["."]'
fi
MODULES=${MODULES:-[\".\"]}
jq -e 'type == "array" and length > 0 and all(.[]; type == "string" and length > 0 and (test("(^|/)\\.\\.(/|$)") | not) and (startswith("/") | not))' >/dev/null 2>&1 <<<"${MODULES:-}" ||
  refuse "modules is not a JSON list of folders inside the repository"

for s in prepare:PREPARE cleanup:CLEANUP; do
  var=${s#*:}
  p=${!var:-}
  [ -n "$p" ] || continue
  case $p in /* | ../* | */../* | *\\*) refuse "${s%%:*} script $p is not a path inside the repository" ;; esac
done
node_why=$(node_refusal "${NODE_VERSION:-}" "${NODE_VERSION_FILE:-}") || refuse "$node_why"

why=$(extra_checks_refusal "${EXTRA_CHECKS:-[]}" "$OS" os "" 60) || refuse "$why"
# A tag is the whole tree, so an entry's paths do not narrow it.
extra=$(extra_checks "${EXTRA_CHECKS:-[]}" | jq -c '[.[] | {task, runner, minutes, "job-minutes"}]')

targets=$(jq -c '[unique[] | {target: .}]' <<<"$BUILD_TARGETS")
# private-modules: each name judged here, in the plan, before job modules mints a token for them.
pm=${PRIVATE_MODULES:-[]}
pm_why=$(private_modules_refusal "$pm") || refuse "$pm_why"
run=$(jq -n -c --argjson t "$targets" --argjson api "${API:-true}" --argjson extra "$extra" --argjson pm "$pm" '{modules: ($pm | length > 0), "build-matrix": ($t | length > 0), api: $api, "extra-check": ($extra | length > 0)}')
out run "$run"
out targets "$targets"
out extra "$extra"
out depth "$([ "${EXTRA_CHECKS_HISTORY:-false}" = true ] && echo 0 || echo 1)"
out version "${TAG:-}"
echo "release-plan: os-proof ${OS_PROOF:-report}; build-matrix $(jq -r '[.[].target] | if length > 0 then join(" ") else "off" end' <<<"$targets"); api ${API:-true}; extra-check $(jq -r '[.[] | .task + " on " + .runner] | if length > 0 then join(", ") else "off" end' <<<"$extra")"
