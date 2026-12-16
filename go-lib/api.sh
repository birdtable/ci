#!/usr/bin/env bash
# api: each module's exported API against its newest tag before HEAD, with apidiff: an incompatible
# change is red, one line per change. A tag at HEAD itself is not compared against: on a release it is
# the tag being released. A module with no earlier tag has nothing to compare and passes, saying so.
# go-release-proof.yml passes RELEASE_TAG, the tag being released: a module whose tag it is, with a
# major version above the earlier tag's, has a new API by design, and passes, saying so.
# API_NEXT, the tag the next release will carry, is the same for a change not yet released: a module
# whose tag it is, with a major version above the earlier tag's, or, in a v0 module, a minor version
# above it, has a new API by design. A release of that module with any other tag is red.
# A package main is left out: its exported names cannot be imported, so removing or changing one is no
# API break. Which packages are main is read from the earlier tag's tree, so a library that became a
# main still reports what it removed.
# The root module's tags are v*, a module in a folder's are <folder>/v*. Its page: docs/go-lib.md,
# "Jobs" and "Failure messages".
#
# In (environment): MODULES (JSON list), RELEASE_TAG (empty but on a release), API_NEXT (empty, or a
# tag such as v0.8.0 or <folder>/v0.8.0), PREPARE (empty, or the caller's prepare script, a
# repository-relative path, run in the earlier tag's tree before it is read), RUNNER_TEMP. Run from
# the caller's checkout, with its tags.
# Out: "api: <change>" per incompatible change, and exit 1 on any.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# major prints a v<major>.<minor>.<patch> tag's major version, 0 when it is not one.
major() {
  if [[ $1 =~ ^v([0-9]+)\. ]]; then echo "${BASH_REMATCH[1]}"; else echo 0; fi
}

# minor prints a v<major>.<minor>.<patch> tag's minor version, 0 when it is not one.
minor() {
  if [[ $1 =~ ^v[0-9]+\.([0-9]+)\. ]]; then echo "${BASH_REMATCH[1]}"; else echo 0; fi
}

# breaks_allowed says what a release tag $2 (without its folder) may change in the API of the earlier
# tag $1 (the same): "major" for a higher major version, "minor" for a higher minor version of a v0
# module, nothing for any other.
breaks_allowed() {
  if [ "$(major "$2")" -gt "$(major "$1")" ]; then
    echo major
  elif [ "$(major "$1")" -eq 0 ] && [ "$(major "$2")" -eq 0 ] && [ "$(minor "$2")" -gt "$(minor "$1")" ]; then
    echo minor
  fi
}

apidiff=$(tool apidiff golang.org/x/exp/cmd/apidiff@v0.0.0-20261113113407-e3970619a1a4)
tmp=${RUNNER_TEMP:-/tmp}/go-lib-api
rm -rf "$tmp"
mkdir -p "$tmp"
i=0
while IFS= read -r m; do
  i=$((i + 1))
  prefix=
  [ "$m" = . ] || prefix=$m/
  tag=$(git tag --list "${prefix}v*" --no-contains HEAD --sort=-v:refname | head -n 1)
  if [ -z "$tag" ]; then
    echo "api: module $m: no ${prefix}v* tag before HEAD yet, so nothing to compare"
    continue
  fi
  rel=${RELEASE_TAG:-}
  next=
  [[ ${API_NEXT:-} == "${prefix}v"* ]] && next=$API_NEXT
  if [[ $rel == "${prefix}v"* ]]; then
    if [ -n "$next" ] && [ "$rel" != "$next" ]; then
      bad "api: module $m: $rel is released, but api-next is $next"
      continue
    fi
    if [ "$(breaks_allowed "${tag#"$prefix"}" "${rel#"$prefix"}")" = major ]; then
      echo "api: module $m: $rel is a new major version after $tag, so its API is new by design"
      continue
    fi
    kind=
    [ -z "$next" ] || kind=$(breaks_allowed "${tag#"$prefix"}" "${rel#"$prefix"}")
    if [ -n "$kind" ]; then
      echo "api: module $m: $rel is a new minor version of a v0 module after $tag, so its API is new by design"
      continue
    fi
  elif [ -n "$next" ]; then
    case $(breaks_allowed "${tag#"$prefix"}" "${next#"$prefix"}") in
      major)
        echo "api: module $m: api-next $next is a new major version after $tag, so its API is new by design"
        continue
        ;;
      minor)
        echo "api: module $m: api-next $next is a new minor version of a v0 module after $tag, so its API is new by design"
        continue
        ;;
    esac
    echo "api: module $m: api-next $next is neither a new major version nor a new minor version of a v0 module after $tag, so it allows no change"
  fi
  path=$(cd "$m" && go list -m) || {
    bad "api: module $m: go list -m failed"
    continue
  }
  old=$tmp/old$i
  git worktree add --quiet --detach "$old" "$tag" || {
    bad "api: module $m: $tag could not be checked out"
    continue
  }
  # The earlier tag's tree is prepared as the head's was, by its own copy of the prepare script, so a
  # package that embeds what prepare writes reads at the tag too. A tag from before the script needed none.
  if [ -n "${PREPARE:-}" ]; then
    if [ ! -f "$old/$PREPARE" ]; then
      echo "api: module $m: $tag holds no $PREPARE, so its tree is read as it is"
    elif ! (cd "$old" && bash "$PREPARE"); then
      bad "api: module $m: prepare ($PREPARE) failed at $tag"
      git worktree remove --force "$old"
      continue
    fi
  fi
  echo "api: module $m ($path) against $tag"
  # shellcheck disable=SC2086 # apidiff is a command and its arguments
  if ! (cd "$old/$m" && $apidiff -m -w "$tmp/$i.export" "$path"); then
    bad "api: module $m: apidiff could not read $tag"
  elif ! report=$(cd "$m" && $apidiff -m -incompatible "$tmp/$i.export" "$path"); then
    bad "api: module $m: apidiff could not read the tree"
  elif ! mains=$(cd "$old/$m" && go list -e -f '{{if eq .Name "main"}}{{.ImportPath}}{{end}}' ./...); then
    bad "api: module $m: go list could not read $tag"
  else
    # apidiff names a package by its folder in the module ("./cmd/tool.Name: removed"), and the root
    # package's names bare ("Name: removed"). main_dirs holds the folders that were package main at $tag.
    main_dirs=()
    while IFS= read -r ip; do
      ip=${ip%$'\r'}
      [ -n "$ip" ] || continue
      if [ "$ip" = "$path" ]; then main_dirs+=(.); else main_dirs+=("./${ip#"$path"/}"); fi
    done <<<"$mains"
    [ -z "$report" ] || printf '%s\n' "$report"
    while IFS= read -r line; do
      line=${line%$'\r'}
      case $line in
      "- "*)
        body=${line#- }
        is_main=
        # Three forms: "./dir.Name: ..." (a child package), a bare "Name: ..." (the root package), and
        # "package <import path>: removed" (a package gone whole) or a type of another package written
        # with its full path, whose name holds a "/" before its ": ".
        name=${body%%: *}
        for d in ${main_dirs[@]+"${main_dirs[@]}"}; do
          if [[ $body == "package "* ]]; then
            if [ "$d" = . ]; then
              [ "$name" != "package $path" ] || is_main=1
            else
              [ "$name" != "package $path/${d#./}" ] || is_main=1
            fi
          elif [ "$d" = . ]; then
            [[ $body == ./* || $name == */* ]] || is_main=1
          elif [[ $body == "$d".* ]]; then
            rest=${name#"$d".}
            [[ $rest == */* ]] || is_main=1
          fi
        done
        if [ -n "$is_main" ]; then
          echo "api: module $m: $body is in a package main, which has no API"
        else
          bad "api: $body"
        fi
        ;;
      esac
    done <<<"$report"
  fi
  git worktree remove --force "$old"
done < <(json_lines "${MODULES:-[\".\"]}")
exit "$failed"
