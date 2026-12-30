# shellcheck shell=bash
# go-lib's shared helpers, sourced by the scripts beside it. Its page: docs/go-lib.md.
# Each runs under bash on Linux, macOS and Windows (Git Bash), with jq on PATH.

# nl and failed are read by the scripts that source this file.
# shellcheck disable=SC2034
nl=$'\n'

# red prints a GitHub error line and exits 1. Every message starts with its job's name.
red() {
  echo "::error title=go-lib::$*"
  exit 1
}

# shellcheck source=go-lib/names.sh
. "$(dirname "${BASH_SOURCE[0]}")/names.sh"

# holds_fuzz is true in a hunt whose repository is neither private nor internal: the run then holds back
# output (docs/go-lib.md, "What a hunt shows"). The hunt jobs alone set HUNT_VISIBILITY, to the
# repository's visibility; set and empty, or any other word, holds.
holds_fuzz() {
  [ -n "${HUNT_VISIBILITY+set}" ] || return 1
  case $HUNT_VISIBILITY in private | internal) return 1 ;; esac
}

# bad prints a GitHub error line and the same line in the job summary, and marks the script red;
# the script ends with exit "$failed", so every finding is printed before it fails.
failed=0
bad() {
  echo "::error title=go-lib::$*"
  summary "$*"
  # shellcheck disable=SC2034
  failed=1
}

# out writes key=value to the step's output file (stdout when unset, as the fixtures read it).
out() {
  printf '%s=%s\n' "$1" "$2" >>"${GITHUB_OUTPUT:-/dev/stdout}"
}

# summary adds a line to the job summary (nowhere when unset).
summary() {
  printf '%s\n' "$*" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
}

# dur_secs prints a Go duration of hours, minutes and seconds ("10m", "1h30m", "90s") in seconds,
# or fails on anything else.
dur_secs() {
  local d=$1 h=0 m=0 s=0
  [[ $d =~ ^(([0-9]+)h)?(([0-9]+)m)?(([0-9]+)s)?$ ]] && [ -n "$d" ] || return 1
  h=${BASH_REMATCH[2]:-0} m=${BASH_REMATCH[4]:-0} s=${BASH_REMATCH[6]:-0}
  echo $((10#$h * 3600 + 10#$m * 60 + 10#$s))
}

# is_macos says whether a runner label is a hosted macOS runner, Intel or Apple silicon: a macos- label,
# or an xcode- one (xcode-27), which GitHub hosts on macOS too.
is_macos() {
  [[ $1 =~ ^(macos|xcode)- ]]
}

# is_intel_macos says whether a runner label is a hosted Intel macOS runner: macos-13, a -large
# label (not -xlarge), or one ending in -intel. Such a leg is report-only (docs/go-lib.md).
is_intel_macos() {
  [[ $1 =~ ^macos-13(-large)?$ || $1 =~ ^macos-[0-9a-z]+-large$ || $1 =~ ^macos-.*-intel$ ]]
}

# scaled_secs prints seconds × scale, rounded up: $1 seconds, $2 scale (1, 2, 1.5).
scaled_secs() {
  awk -v s="$1" -v k="$2" 'BEGIN { v = s * k; r = int(v); if (r < v) r++; print r }'
}

# job_minutes prints a test job's timeout-minutes: ceil(test-timeout × scale) + 5, with the
# scale on macOS alone. $1 test-timeout in seconds, $2 scale, $3 runner.
job_minutes() {
  local secs=$1
  if is_macos "$3"; then secs=$(scaled_secs "$1" "$2"); fi
  echo $(((secs + 59) / 60 + 5))
}

# rfc3339 prints an epoch second as RFC 3339 UTC, with GNU date (Linux, Git Bash) or BSD date (macOS).
rfc3339() {
  date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ
}

# module_of prints the module (from the newline list $2) that holds repo-relative dir $1: the longest
# module folder that is $1 or a parent of it, "." when none is.
module_of() {
  local d=$1 m best=. len=-1
  for m in $2; do
    [ "$m" = . ] && continue
    if [ "$d" = "$m" ] || [[ $d == "$m"/* ]]; then
      [ "${#m}" -gt "$len" ] && { best=$m; len=${#m}; }
    fi
  done
  printf '%s' "$best"
}

# json_lines prints each string of JSON list $1 on its own line (nothing for []), or fails when $1 is
# not a JSON list of strings. jq's -e is not used: it fails an empty list, which prints nothing.
json_lines() {
  local s
  s=$(jq -r 'if type == "array" and all(.[]; type == "string") then .[] else error end' <<<"$1") ||
    return 1
  [ -z "$s" ] || printf '%s\n' "${s//$'\r'/}"
}

# extra_checks prints extra-checks' jobs as a JSON list of {task, runner, minutes, job-minutes, paths},
# minutes 10 when the entry names no timeout, paths [] when it names none (settings.sh checks both values).
# minutes is the limit of the step that runs the check, job-minutes its job's: the 10 more are for the
# set-up before it and the cleanup after it, and are added here alone, since a workflow cannot add. An
# entry is a task's name, or an object with task and, as it likes, timeout, systems, paths, and
# go-version-file and node-version-file (content.yml's alone: rows carry them as go and node, "" for
# none; extra_checks_refusal's fourth argument allows them). A name,
# and an object with no systems, runs on ubuntu-latest; else once on each system. Fails on any other
# shape.
extra_checks() {
  jq -c 'def str: type == "string";
    if type != "array" then error("shape") else . end
    | map(if str then {task: .} else . end
        | if type == "object" and (keys - ["go-version-file", "node-version-file", "paths", "repeat", "run", "systems", "task", "timeout"]) == [] and (has("task") != has("run")) and ((.task // .run) | str)
            and (if has("systems") then (.systems | type == "array" and length > 0 and all(.[]; str)) else true end)
            and ((.["go-version-file"] // "") | str) and ((.["node-version-file"] // "") | str)
          then . as $e | (.systems // ["ubuntu-latest"])[] as $r | (if (($e.repeat // 0) | type) == "number" and ($e.repeat // 0) >= 1 then range(1; ($e.repeat | floor) + 1) else 0 end) as $k | ($e.timeout // 10 | if type == "number" then floor else . end) as $m | {task: ($e.task // $e.run), run: ($e.run // ""), runner: $r, rep: $k, repeat: ($e.repeat // 0), minutes: $m, "job-minutes": ($m | if type == "number" then . + 10 else . end), paths: ($e.paths // []), go: ($e["go-version-file"] // ""), node: ($e["node-version-file"] // "")}
          else error("shape") end)' <<<"$1" 2>/dev/null
}

# node_refusal checks node-version, $1, and node-version-file, $2, the Node every job that runs prepare
# sets up (actions/setup-node-npm), and prints why not, returning 1, or prints nothing. One or neither:
# a release as go-release's node-version takes it, or a path inside the repository. The file's text is
# read where Node is set up, in each job, at the commit under test.
node_refusal() {
  if [ -n "$1" ] && [ -n "$2" ]; then
    echo "node-version and node-version-file are both set: set one"
    return 1
  fi
  if [ -n "$1" ] && ! [[ $1 =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "node-version is '$1', which is not a release such as 24 or 24.11.1"
    return 1
  fi
  case $2 in /* | ../* | */../* | *\\* | .. | */..)
    echo "node-version-file, $2, is not a path inside the repository"
    return 1
    ;;
  esac
}

# private_modules_refusal checks private-modules, $1, and prints why not, returning 1, or prints nothing:
# a JSON list (empty for none) of repository names of the caller's organization, each once, each of 1 to
# 100 letters, digits, '.', '_' or '-', and not dots alone. Each workflow that takes private-modules runs
# it before any app token is minted: the names become the token's repositories.
private_modules_refusal() {
  local bad
  jq -e 'type == "array" and all(.[]; type == "string")' >/dev/null 2>&1 <<<"$1" || {
    echo "private-modules is not a JSON list of repository names"
    return 1
  }
  bad=$(jq -r 'first(.[] | select(test("^[A-Za-z0-9._-]{1,100}$") and (test("^\\.+$") | not) | not)) // empty | @json' <<<"$1")
  [ -z "$bad" ] || {
    echo "private-modules names $bad, which is not a repository name: 1 to 100 letters, digits, '.', '_' or '-', not dots alone"
    return 1
  }
  jq -e 'length == (unique | length)' >/dev/null <<<"$1" || {
    echo "private-modules names a repository twice"
    return 1
  }
}

# extra_checks_refusal checks extra-checks, $1, and prints why not, returning 1, or prints nothing. $2 is
# the JSON list of runners an entry may name as a system, $3 what that list is called in the message,
# $5 the most minutes an entry's timeout may be (10 when absent; go-nightly passes 60).
extra_checks_refusal() {
  local extra
  { ! jq -e . <<<"$1" >/dev/null 2>&1 || jq -e 'type != "array" or ([.[] | objects | select(has("task") and has("run"))] == [])' <<<"$1" >/dev/null 2>&1; } || {
    echo "extra-checks holds an entry with both task and run: name the check one way"
    return 1
  }
  extra=$(extra_checks "$1") || {
    echo 'extra-checks is not a JSON list of task names and {"task": name, "timeout": minutes, "systems": [runner]} objects'
    return 1
  }
  jq -e 'all(.[] | select(.run == ""); .task | test("\\A[A-Za-z0-9_][A-Za-z0-9_:./-]*\\z"))' <<<"$extra" >/dev/null || {
    echo "extra-checks holds an entry that is not a task's name"
    return 1
  }
  # run: content.yml's ($4 is toolchain) a script of the repository in place of a task, a path from its root,
  # as the toolchain files are written; whether it is a tracked executable file is read in the job.
  if [ "${4:-}" != toolchain ]; then
    jq -e '[.[] | select(.run != "")] == []' <<<"$extra" >/dev/null || {
      echo "extra-checks holds run, which only content.yml takes"
      return 1
    }
  else
    jq -e 'all(.[] | select(.run != "") | .run; test("\\A[A-Za-z0-9._/-]+\\z") and (startswith("/") or startswith("-") | not)
      and (split("/") | all(.[]; . != "" and . != "." and . != "..")))' <<<"$extra" >/dev/null || {
      echo "extra-checks holds a run that is not a path from the repository's root of [A-Za-z0-9._/-], with no . or .. part"
      return 1
    }
  fi
  # go-version-file and node-version-file: content.yml's ($4 is toolchain). Each a path inside the
  # repository, written from its root as [A-Za-z0-9._/-]+, not absolute, with no . or .. part and no
  # leading -; whether it is a tracked file is read in the job (content/toolchain.sh).
  if [ "${4:-}" != toolchain ]; then
    jq -e '[.[] | select(.go != "" or .node != "")] == []' <<<"$extra" >/dev/null || {
      echo "extra-checks holds go-version-file or node-version-file, which only content.yml takes"
      return 1
    }
  else
    jq -e 'all(.[] | .go, .node; . == "" or (test("\\A[A-Za-z0-9._/-]+\\z") and (startswith("/") or startswith("-") | not)
      and (split("/") | all(.[]; . != "" and . != "." and . != ".."))))' <<<"$extra" >/dev/null || {
      echo "extra-checks holds a go-version-file or node-version-file that is not a path from the repository's root of [A-Za-z0-9._/-], with no . or .. part"
      return 1
    }
  fi
  jq -e --argjson os "$2" '[.[] | objects | .systems // [] | .[]] - $os == []' <<<"$1" >/dev/null || {
    echo "extra-checks names a system that $3 does not list"
    return 1
  }
  # A job is named by its task, its repeat number and its system: the names must differ, and a task on
  # a system is either one job or repeated, not both.
  jq -e '(map([.task, .runner, .rep]) | unique | length) == length
    and (group_by([.task, .runner]) | all(.[]; (map(.rep > 0) | unique | length) == 1))' <<<"$extra" >/dev/null || {
    echo "extra-checks names a task twice on one system"
    return 1
  }
  jq -e 'length <= 256' <<<"$extra" >/dev/null || {
    echo "extra-checks makes more than 256 jobs, which is more than GitHub's matrix holds"
    return 1
  }
  # repeat: go-nightly alone ($6 is repeat), a whole number from 1 to 10; each repeat is its own job.
  if [ "${6:-}" != repeat ]; then
    jq -e '[.[] | objects | has("repeat")] | any | not' <<<"$1" >/dev/null || {
      echo "extra-checks holds repeat, which only go-nightly.yml takes"
      return 1
    }
  else
    jq -e '[.[] | objects | select(has("repeat")) | .repeat | select((type == "number" and . == floor and . >= 1 and . <= 10) | not)] == []' <<<"$1" >/dev/null || {
      echo "extra-checks holds a repeat that is not a whole number from 1 to 10"
      return 1
    }
  fi
  jq -e --arg max "${5:-10}" '[.[] | objects | select(has("timeout")) | .timeout
    | select((type == "number" and . == floor and . >= 1 and . <= ($max | tonumber)) | not)] == []' <<<"$1" >/dev/null || {
    echo "extra-checks holds a timeout that is not a whole number of minutes from 1 to ${5:-10}"
    return 1
  }
  jq -e '[.[] | objects | select(has("paths")) | .paths
    | select((type == "array" and length > 0 and all(.[]; type == "string" and test("\\A[^\\s[:cntrl:]]+\\z"))) | not)] == []' \
    <<<"$1" >/dev/null || {
    echo "extra-checks holds paths that are not a list of globs without spaces"
    return 1
  }
  jq -e 'group_by(.task) | all(.[]; (map(.paths | sort) | unique | length) == 1)' <<<"$extra" >/dev/null || {
    echo "extra-checks names one task with two different paths"
    return 1
  }
}

# tool prints the command for a tool the repository pins, else go-lib's own pin as a go run:
# on PATH (setup-go-lib puts each tools.lock tool there), else tools/<name>.mod at the repository's
# root, run as go tool. $1 the tool, $2 go-lib's package@version, empty for none.
tool() {
  if command -v "$1" >/dev/null 2>&1; then
    printf '%s' "$1"
  elif [ -f "${CI_ROOT:-$PWD}/tools/$1.mod" ]; then
    printf 'go tool -modfile=%s %s' "${CI_ROOT:-$PWD}/tools/$1.mod" "$1"
  elif [ -n "${2:-}" ]; then
    printf 'go run %s' "$2"
  else
    return 1
  fi
}

# module_pkgs prints module $1's share of CI_PKGS as paths inside the module, or ./... when CI_PKGS
# is empty (the whole of each module); nothing when no package of CI_PKGS is in it.
module_pkgs() {
  local m=$1 p d mods
  if [ -z "${CI_PKGS:-}" ]; then
    printf './...'
    return
  fi
  mods=$(json_lines "${MODULES:-[\".\"]}")
  for p in ${CI_PKGS:-}; do
    d=${p#./}
    d=${d%/}
    [ -n "$d" ] || d=.
    [ "$(module_of "$d" "$mods")" = "$m" ] || continue
    if [ "$d" = "$m" ] || [ "$d" = . ]; then
      printf '. '
    elif [ "$m" = . ]; then
      printf './%s ' "$d"
    else
      printf './%s ' "${d#"$m"/}"
    fi
  done
}

# longest_match reads repo-relative folders, one a line ("." the root), and prints "<name>\t<folder>"
# for each: the name of file $1's line whose path holds the folder longest. A line is "<name> <path>":
# "..." holds every folder, "<p>/..." p and every folder under it, any other path that folder alone,
# and the longer match wins. The name is empty when no line holds the folder, and for every folder
# when $1 is missing. The domains file's rule (pkgs.sh), and split's folder groups' (split.sh).
longest_match() {
  awk -v file="$1" '
    BEGIN {
      n = 0
      while ((getline line < file) > 0) {
        sub(/\r$/, "", line)
        if (line ~ /^[ \t]*(#|$)/) continue
        split(line, f, /[ \t]+/)
        name[n] = f[1]; path[n] = f[2]; n++
      }
    }
    {
      sub(/\r$/, "")
      d = $0; best = -1; found = ""
      for (i = 0; i < n; i++) {
        p = path[i]; score = -1
        if (p == "...") score = 0
        else if (p ~ /\/\.\.\.$/) { p0 = substr(p, 1, length(p) - 4); if (d == p0 || index(d, p0 "/") == 1) score = 2 * length(p0) }
        else if (d == p) score = 2 * length(p) + 1
        if (score > best) { best = score; found = name[i] }
      }
      print found "\t" d
    }'
}
