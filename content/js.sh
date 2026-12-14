#!/usr/bin/env bash
# content/js.sh: content.yml's js setting, refused before any job runs, and the globs of its legs. The
# setting is one JSON object, off when empty or {}:
#
#   {"node-version-file": ".node-version", "dir": "frontend", "vitest": true,
#    "storybook": {"command": "npm run build-storybook", "paths": ["frontend/src/shared/**"]},
#    "node-test": ["lambda"], "timeout": 15}
#
# Each leg is its own job and runs only when changes switches its check on (docs/content.md, "js"):
# extra-check:js:vitest over dir, extra-check:js:storybook over its paths, extra-check:js:node-test:<directory>
# over that directory (the extra-check: names place no file, as docs/selection.md says).
# Its page: docs/content.md, "js".
#
# In (environment): JS (the setting). Out ($GITHUB_OUTPUT, stdout when unset): js-paths, the lines
# "<check> <glob>" that the changes action reads as whole-tree checks. Red on a setting it refuses, naming it.
# Sourced, it defines js_legs <setting> <skip: true or false> <checks json>, which content/plan.sh reads.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

# js_path_ok <path>: a path from the repository's root of [A-Za-z0-9._/-], with no . or .. part.
js_path_ok() {
  [ "$1" = . ] && return 0
  [[ $1 =~ ^[A-Za-z0-9._/-]+$ && $1 != /* && $1 != -* ]] || return 1
  case /$1/ in */./* | */../* | *//*) return 1 ;; esac
}

# js_refusal <setting>: why the setting is refused, or nothing (status 1 when refused).
js_refusal() {
  local s=$1 d n
  jq -e 'type == "object"' <<<"$s" >/dev/null 2>&1 || { echo "js is not a JSON object"; return 1; }
  jq -e '(keys - ["dir", "node-test", "node-version-file", "storybook", "timeout", "vitest"]) == []' <<<"$s" >/dev/null ||
    { echo "js holds a key it does not take: dir, node-test, node-version-file, storybook, timeout, vitest"; return 1; }
  jq -e '(.vitest // false | type == "boolean") and ((.["node-test"] // []) | type == "array" and all(.[]; type == "string"))
    and ((.storybook // {}) | type == "object" and (keys - ["command", "paths"]) == [])
    and ((.dir // ".") | type == "string") and ((.["node-version-file"] // "") | type == "string")' <<<"$s" >/dev/null ||
    { echo "js holds a value of the wrong type"; return 1; }
  jq -e '.vitest == true or ((.storybook // {}) != {}) or ((.["node-test"] // []) != [])' <<<"$s" >/dev/null ||
    { echo "js names no leg: set vitest, storybook or node-test"; return 1; }
  n=$(jq -r '.["node-version-file"] // ""' <<<"$s")
  js_path_ok "$n" && [ -n "$n" ] ||
    { echo "js needs node-version-file, a path from the repository's root of [A-Za-z0-9._/-], with no . or .. part"; return 1; }
  d=$(jq -r '.dir // "."' <<<"$s")
  js_path_ok "$d" || { echo "js dir, $d, is not a path from the repository's root of [A-Za-z0-9._/-], with no .. part"; return 1; }
  while IFS= read -r d; do
    js_path_ok "$d" && [ "$d" != . ] || { echo "js node-test holds $d, which is not a directory below the repository's root"; return 1; }
  done < <(jq -r '.["node-test"] // [] | .[]' <<<"$s")
  jq -e '(.["node-test"] // []) | length == (unique | length)' <<<"$s" >/dev/null || { echo "js node-test names a directory twice"; return 1; }
  jq -e '(.storybook // {}) | if . == {} then true else (.paths | type == "array" and length > 0 and all(.[]; type == "string" and test("\\A[^\\s[:cntrl:]]+\\z")))
    and ((.command // "npm run build-storybook") | type == "string" and test("\\S")) end' <<<"$s" >/dev/null ||
    { echo "js storybook needs paths, a list of globs without spaces: the shared parts whose change builds it, and a command, if set, that is not empty"; return 1; }
  jq -e '(.timeout // 15) | type == "number" and . == floor and . >= 1 and . <= 30' <<<"$s" >/dev/null ||
    { echo "js timeout is not a whole number of minutes from 1 to 30"; return 1; }
}

# js_legs <setting> <skip> <checks>: the matrix, a JSON list of {leg, name, dir, command, minutes}, of the
# legs the change reaches: each leg whose check changes switched on (a missing key is on, as docs/selection.md
# says a misspelt name must not read as false), and none when the setting is empty.
js_legs() {
  local s=$1 checks=$3
  [ -n "${s//[[:space:]]/}" ] && [ "$s" != '{}' ] && [ "$2" = false ] || { echo '[]'; return 0; }
  jq -c --argjson checks "$checks" '
    def on($k): $checks["extra-check:js:" + $k] != false;
    (.dir // ".") as $dir | (.timeout // 15) as $m
    | [ (if .vitest == true and on("vitest") then {leg: "vitest", name: "vitest", dir: $dir, command: "", minutes: $m} else empty end),
        (if (.storybook // {}) != {} and on("storybook") then {leg: "storybook", name: "storybook", dir: $dir, command: (.storybook.command // "npm run build-storybook"), minutes: $m} else empty end),
        ((.["node-test"] // [])[] as $d | if on("node-test:" + $d) then {leg: "node-test", name: ("node-test " + $d), dir: $d, command: "", minutes: $m} else empty end) ]' <<<"$s"
}

js_paths() { # <setting>: the whole-tree check lines
  jq -r '(.dir // ".") as $dir | (if $dir == "." then "**" else $dir + "/**" end) as $g
    | [ (if .vitest == true then "extra-check:js:vitest \($g)" else empty end),
        ((.storybook // {}) | if . == {} then empty else .paths[] | "extra-check:js:storybook \(.)" end),
        ((.["node-test"] // [])[] | "extra-check:js:node-test:\(.) \(.)/**") ] | unique | .[]' <<<"$1" | tr -d '\r'
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  [ -n "${JS:-}" ] || JS='{}'
  if [ "${JS//[[:space:]]/}" != '{}' ]; then
    why=$(js_refusal "$JS") || red "content: refused: $why"
    lines=$(js_paths "$JS")
    printf 'js-paths<<JS_PATHS\n%s\nJS_PATHS\n' "$lines" >>"${GITHUB_OUTPUT:-/dev/stdout}"
  fi
fi
