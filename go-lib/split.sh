#!/usr/bin/env bash
# split: a system's test legs on the basis the split setting names for it, planned once, in the changes
# job, before plan.sh. Its page: docs/go-lib.md, "split: a system's legs on a basis".
#
# A system is a runner's OS family: linux (ubuntu-*), macos (is_macos: macos-*, xcode-*) or windows
# (windows-*); a key * holds every system split does not name. A system with no key keeps its legs as
# they are, and so does one whose basis is domains with no jobs. The legs it plans are the unit jobs on
# Linux, and os-leg and os-report on every other runner of os.
#   domains   one job per domain, as with no split; jobs puts the named domains together in one job
#             each, its parts the most any of them has (domains.txt's parts=N).
#   folders   one job per group, holding each reached package whose folder the group's paths hold
#             longest (the domains file's rule); a reached package no group holds goes to a job rest.
#   time, size, packages
#             the reached packages in parts jobs of near-equal weight: a package's test time in the
#             times file (time; one with no time there weighs its size, scaled to seconds by the
#             packages that have both), the bytes of its _test.go files (size), or 1 (packages). A
#             package heavier than one part's share is shared between parts by a hash of each test's
#             name (part.sh), unless the task setting runs the tests, which hands a task whole packages.
# Only reached packages run: each domain's reached packages (domain-pkgs), or on a whole-tree run
# every package the domains file gives that domain, listed with that system's GOOS.
#
# In (environment): SPLIT (settings.sh checked it), OS (the changes output os), UNIT, TEST, DOMAINS,
# DOMAIN_PKGS, PARTS (the changes output domain-parts), DOMAINS_FILE, MODULES, TASK, RUN, REASON (the changes
# output reason), and TIMES, the
# times file restored from the cache (go-nightly's parts job writes it; missing is no times): a JSON object
# of runner -> ./folder -> seconds.
# Out ($GITHUB_OUTPUT): split, a JSON object of runner -> {by, jobs}, each job {domain (its name), pkgs
# (./folders, space-separated; none: pkgs.sh's own), parts, shares ([{pkg, k, of}]: pkg's tests whose hash
# gives k of of), packed (its packages are this plan's, and the parts job checks them)}; and reached,
# a JSON object of runner -> its reached packages, for each runner with packed jobs; and reason, REASON with
# split's own line after it when it ignored the times file.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/lib.sh
. "$here/lib.sh"

# go-lib's Linux runner: its runner input (RUNNER), ubuntu-latest when unset, as go-nightly leaves it.
linux=${RUNNER:-ubuntu-latest}
# reason is the changes reason (REASON) with split's own lines after it: the line saying a times file was
# ignored. The changes job passes it up as its reason output.
notes=''
reason_out() {
  local r=${REASON:-} delim
  r=${r%"$nl"}
  [ -z "$notes" ] || r="$r${r:+$nl}${notes%"$nl"}"
  delim="EOF_$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
  printf 'reason<<%s\n%s\n%s\n' "$delim" "$r" "$delim" >>"${GITHUB_OUTPUT:-/dev/stdout}"
}
none() {
  out split '{}'
  out reached '{}'
  reason_out
  exit 0
}
spec_all=${SPLIT:-}
[ -n "$spec_all" ] && [ "$spec_all" != '{}' ] || none
[ -z "${RUN:-}" ] || none
[ "${TEST:-false}" = true ] || none
domains=$(json_lines "${DOMAINS:-[]}")
[ -n "$domains" ] || none
domain_pkgs=${DOMAIN_PKGS:-}
[ -n "$domain_pkgs" ] || domain_pkgs='{}'
parts=${PARTS:-}
[ -n "$parts" ] || parts='{}'
# The times file is data from the cache, never code: it is taken only when it is at most times_cap bytes
# and a JSON object of runner -> ./folder -> a non-negative finite number of seconds. Anything else is
# ignored with a line saying why, and time weighs every package by its size.
times='{}'
times_cap=1048576
times_shape='type == "object" and all(.[]; type == "object" and all(to_entries[];
  (.key | startswith(".") and (test("\\s") | not)) and (.value | type == "number" and . >= 0 and (isinfinite | not))))'
if [ -n "${TIMES:-}" ] && [ -f "$TIMES" ]; then
  if [ "$(wc -c <"$TIMES" | tr -d ' ')" -gt "$times_cap" ]; then
    why="is over $times_cap bytes"
  elif jq -e "$times_shape" >/dev/null 2>&1 <"$TIMES"; then
    times=$(jq -c . <"$TIMES")
    why=
  else
    why="is not a JSON object of runner to ./folder to seconds"
  fi
  if [ -n "$why" ]; then
    echo "go-lib: split: the times file $why, so it is ignored and time weighs by size"
    summary "split: the times file $why, so it is ignored and time weighs by size"
    notes="${notes}split: the times file $why, so it is ignored and time weighs by size$nl"
  fi
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

family() {
  if [ "$1" = "$linux" ]; then
    echo linux
  elif is_macos "$1"; then
    echo macos
  else
    case $1 in
    ubuntu-*) echo linux ;;
    windows-*) echo windows ;;
    *) echo '' ;;
    esac
  fi
}

# pkg_map prints "<domain>\t<./folder>" for every package of each module, as GOOS $1 lists them, once a
# GOOS. A missing domains file gives every package the domain all.
pkg_map() {
  local f=$work/map.${1:-host}
  if [ ! -f "$f" ]; then
    if [ -n "$1" ]; then GOOS=$1 MAP=true bash "$here/pkgs.sh" >"$f"; else MAP=true bash "$here/pkgs.sh" >"$f"; fi
  fi
  cat "$f"
}

# reached prints the reached packages of every domain of the run, one ./folder a line, sorted, for
# GOOS $1: a domain's own reached packages, else every package the domains file gives it.
reached() {
  local d p df=${DOMAINS_FILE:-.github/ci/domains.txt}
  for d in $domains; do
    p=$(jq -r --arg d "$d" '.[$d] // ""' <<<"$domain_pkgs" | tr -d '\r')
    if [ -n "$p" ]; then
      tr ' ' '\n' <<<"$p"
    elif [ "$d" = all ] || [ ! -f "$df" ]; then
      pkg_map "$1" | cut -f2
    else
      pkg_map "$1" | awk -F '\t' -v d="$d" '$1 == d { print $2 }'
    fi
  done | awk 'NF { sub(/\/$/, ""); if ($0 !~ /^\.(\/|$)/) $0 = "./" $0; print }' | sort -u
}

# test_bytes prints "<./folder>\t<bytes of its _test.go files>" for each folder on stdin.
test_bytes() {
  local d b f
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    b=0
    for f in "$d"/*_test.go; do
      [ -f "$f" ] || continue
      b=$((b + $(wc -c <"$f")))
    done
    printf '%s\t%s\n' "$d" "$b"
  done
}

# pack lays weighted packages, {pkg, w}, in $1 parts: heaviest first, each to the lightest part (the
# lowest of equals), a share of a package to a part that holds no other share of it where one is
# lightest. A package heavier than total/parts is shared in ceil(w / (total/parts)) shares, at most
# parts, when $2 is true. Prints the non-empty parts, numbered again from 1.
# shellcheck disable=SC2016 # jq's own variables
pack='
($items | map(.w) | add // 0) as $total
| (if $total > 0 then $total / $n else 1 end) as $t
| [$items[] | if $share and $n > 1 and $total > 0 and .w > $t
    then (([((.w / $t) | ceil), $n] | min) as $of | . as $p | range(1; $of + 1) | {pkg: $p.pkg, w: ($p.w / $of), k: ., of: $of})
    else . end]
| sort_by([-.w, .pkg, (.k // 0)])
| reduce .[] as $it ([range($n) | {load: 0, items: []}];
    . as $bins
    | ([range($n) | select(($it.k == null) or ([$bins[.].items[] | select(.pkg == $it.pkg)] == []))]) as $free
    | (if $free == [] then [range($n)] else $free end) as $cand
    | ($cand | min_by($bins[.].load)) as $i
    | .[$i].load += $it.w | .[$i].items += [$it])
| map(select(.items != []))
| length as $m
| [to_entries[] | .key as $j | .value
    | {domain: $by, part: ($j + 1), parts: $m, weight: (.load * 100 | round / 100),
       pkgs: ([.items[].pkg] | unique | join(" ")),
       shares: [.items[] | select(.k != null) | {pkg, k, of}], packed: true}]'

plan='{}' reach='{}'
runners=''
[ "${UNIT:-true}" = true ] && runners=$linux
for r in $(json_lines "${OS:-[]}"); do
  # ubuntu-latest in os is the Linux runner, the runner input when it names another: no second Linux leg.
  [ "$r" = "$linux" ] || [ "$r" = ubuntu-latest ] || runners="$runners$nl$r"
done
while IFS= read -r r; do
  [ -n "$r" ] || continue
  fam=$(family "$r")
  spec=$(jq -c --arg f "$fam" 'if $f != "" and has($f) then .[$f] else .["*"] // empty end' <<<"$spec_all")
  [ -n "$spec" ] || continue
  by=$(jq -r '.by' <<<"$spec" | tr -d '\r')
  goos=''
  case $fam in linux) goos=linux ;; macos) goos=darwin ;; windows) goos=windows ;; esac
  case $by in
  domains)
    jq -e 'has("jobs")' >/dev/null <<<"$spec" || continue
    jobs=''
    grouped=''
    while IFS=$'\t' read -r job members; do
      [ -n "$job" ] || continue
      in_run='' pkgs=''
      for d in $members; do
        grep -qxF -- "$d" <<<"$domains" || continue
        in_run="$in_run $d"
        grouped="$grouped$d$nl"
      done
      [ -n "$in_run" ] || continue
      # shellcheck disable=SC2086 # in_run is a list of domain names
      # shellcheck disable=SC2030 # reached reads domains, set for this run alone
      pkgs=$(domains=$(printf '%s\n' $in_run) && reached "$goos" | tr '\n' ' ')
      pkgs=${pkgs% }
      [ -n "$pkgs" ] || continue
      # shellcheck disable=SC2086 # the domains, one a word
      n=$(jq -n -r --argjson p "$parts" '[$ARGS.positional[] | $p[.] // 1] | max' --args $in_run | tr -d '\r')
      jobs="$jobs$(jq -n -c --arg job "$job" --arg pkgs "$pkgs" --argjson n "$n" \
        '{domain: $job, pkgs: $pkgs} + (if $n > 1 then {part: 1, parts: $n} else {} end)')$nl"
      echo "go-lib: split: $r: job $job:$in_run, $(wc -w <<<"$pkgs" | tr -d ' ') packages$([ "$n" -gt 1 ] && echo ", parts $n")"
    done < <(jq -r '.jobs | to_entries[] | "\(.key)\t\(.value | join(" "))"' <<<"$spec" | tr -d '\r')
    # shellcheck disable=SC2031 # the run's own domains, not the subshell's
    for d in $domains; do
      grep -qxF -- "$d" <<<"$grouped" || jobs="$jobs$(jq -n -c --arg d "$d" '{domain: $d}')$nl"
    done
    plan=$(jq -c --arg r "$r" --argjson jobs "$(jq -s -c . <<<"$jobs")" '.[$r] = {by: "domains", jobs: $jobs}' <<<"$plan")
    ;;
  folders)
    all=$(reached "$goos")
    [ -n "$all" ] || continue
    jq -r '.groups | to_entries[] | .key as $g | .value[] | "\($g) \(.)"' <<<"$spec" | tr -d '\r' >"$work/groups"
    # shellcheck disable=SC2001 # a leading ./ on each line
    jobs=$(sed 's#^\./##' <<<"$all" | longest_match "$work/groups" |
      jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {job: (if .[0] == "" then "rest" else .[0] end),
          pkg: (if .[1] == "." then "." else "./" + .[1] end)})
        | group_by(.job) | map({domain: .[0].job, part: 1, parts: 1, pkgs: (map(.pkg) | join(" ")), shares: [], packed: true})')
    plan=$(jq -c --arg r "$r" --argjson jobs "$jobs" '.[$r] = {by: "folders", jobs: $jobs}' <<<"$plan")
    # shellcheck disable=SC2086 # the packages, one a word
    reach=$(jq -c --arg r "$r" '.[$r] = ($ARGS.positional)' --args $all <<<"$reach")
    ;;
  time | size | packages)
    all=$(reached "$goos")
    [ -n "$all" ] || continue
    n=$(jq -r '.parts' <<<"$spec" | tr -d '\r')
    share=true
    [ -z "${TASK:-}" ] || share=false
    if [ "$by" = packages ]; then
      items=$(jq -R -s -c 'split("\n") | map(select(length > 0) | {pkg: ., w: 1})' <<<"$all")
    else
      items=$(test_bytes <<<"$all" | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {pkg: .[0], w: (.[1] | tonumber)})')
      if [ "$by" = time ]; then
        items=$(jq -c --argjson t "$(jq -c --arg r "$r" '.[$r] // {}' <<<"$times")" '
          [.[] | select($t[.pkg] | type == "number")] as $both
          | (if ($both | map(.w) | add // 0) > 0 then ($both | map($t[.pkg]) | add) / ($both | map(.w) | add) else 1 end) as $k
          | map(if ($t[.pkg] | type == "number") then .w = $t[.pkg] else .w = (.w * $k) end)' <<<"$items")
        timed=$(jq -r --argjson t "$(jq -c --arg r "$r" '.[$r] // {}' <<<"$times")" '[.[] | select($t[.pkg] | type == "number")] | length' <<<"$items" | tr -d '\r')
        echo "go-lib: split: $r: $timed of $(wc -l <<<"$all" | tr -d ' ') packages have a time on main; the rest weigh their size"
        summary "split: $r: $timed of $(wc -l <<<"$all" | tr -d ' ') packages have a time on main; the rest weigh their size"
      fi
    fi
    jobs=$(jq -n -c --argjson items "$items" --argjson n "$n" --argjson share "$share" --arg by "$by" "$pack")
    plan=$(jq -c --arg r "$r" --arg by "$by" --argjson jobs "$jobs" '.[$r] = {by: $by, jobs: $jobs}' <<<"$plan")
    # shellcheck disable=SC2086 # the packages, one a word
    reach=$(jq -c --arg r "$r" '.[$r] = ($ARGS.positional)' --args $all <<<"$reach")
    ;;
  esac
  jq -r --arg r "$r" '.[$r] // empty | .by as $by | .jobs[]
    | "split: \($r) (\($by)): \(.domain)\(if (.parts // 1) > 1 or .packed then " \(.part // 1)/\(.parts // 1)" else "" end): \(if .pkgs then (.pkgs | split(" ") | length | tostring) + " packages" else "its domain" end)\(if .weight then ", weight \(.weight)" else "" end)\(if (.shares // []) != [] then ", shares of " + (.shares | map("\(.pkg) \(.k)/\(.of)") | join(", ")) else "" end)"' <<<"$plan" |
    tr -d '\r' | while IFS= read -r line; do
      echo "go-lib: $line"
      summary "$line"
    done
done <<<"$runners"
out split "$plan"
out reached "$reach"
reason_out
