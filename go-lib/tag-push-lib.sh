# shellcheck shell=bash
# tag-push's shared helpers, sourced by go-lib/tag-push-*.sh. Its page: docs/tag-push.md.
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

refuse() { red "tag-push: ${JOB:+$JOB: }$*"; }

# sum256 prints the sha256 of each file named, or of stdin.
sum256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@" | awk '{print $1}'; else shasum -a 256 "$@" | awk '{print $1}'; fi
}

# lines prints $1's lines, a carriage return and blank lines dropped, one a line.
lines() {
  printf '%s\n' "$1" | tr -d '\r' | awk 'NF'
}

# rel_ok says whether $1 is a path inside a repository, written relative: no leading slash or dash,
# no empty, . or .. or .git component, and only the characters A-Z a-z 0-9 . _ + @ = , ~ - and /.
rel_ok() {
  local p=$1 c
  [[ $p =~ ^[A-Za-z0-9._+@=,~/-]+$ ]] || return 1
  case $p in /* | -*) return 1 ;; esac
  local IFS=/
  for c in $p; do
    case $c in '' | . | .. | .[gG][iI][tT]) return 1 ;; esac
  done
  [[ $p != */ ]] || return 1
}

# tag_ok says whether $1 is a name for a tag git takes, and plain: letters, digits and . _ + - /, first a
# letter or digit.
tag_ok() {
  [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._+/-]*$ ]] && git check-ref-format "refs/tags/$1" 2>/dev/null
}

# dir_digest sets digest to the sha256 of $1's manifest, "<sha256>  <path>" of each file under it, by
# path. Anything under it but a regular file or a folder is refused: a link would hold nothing the
# digest saw.
dir_digest() {
  local d=$1 f m='' odd
  [ -d "$d" ] || refuse "no folder $d"
  odd=$(cd "$d" && find . ! -type f ! -type d | head -1)
  [ -z "$odd" ] || refuse "$odd is neither a file nor a folder"
  while IFS= read -r f; do
    m+="$(sum256 "$d/$f")  $f"$'\n'
  done < <(cd "$d" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
  # shellcheck disable=SC2034 # read by the script that calls it
  digest=$(printf '%s' "$m" | sum256)
}

# gitauth runs git with the token of GH_TOKEN, when it is set, as GitHub's own checkout sends it, in
# git's environment and never in its arguments or the clone's config.
gitauth() {
  if [ -n "${GH_TOKEN:-}" ]; then
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0='http.https://github.com/.extraheader' \
      GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_TOKEN" | base64 | tr -d '\n')" git "$@"
  else
    git "$@"
  fi
}

# check_task_vars refuses unless $1 is a good task-vars input: lines NAME=value, at most 16, a NAME
# of A-Z 0-9 _ that starts with a letter and is not named twice, a value of A-Z a-z 0-9 . _ / @ + , ~
# and - that does not start with a dash, or no value. Nothing else: no space, quote, $, backtick or ;.
check_task_vars() {
  local l name val n=0 seen=$nl
  while IFS= read -r l; do
    [[ $l == *=* ]] || refuse "the task-vars line '$l' is not NAME=value"
    name=${l%%=*}
    val=${l#*=}
    [[ $name =~ ^[A-Z][A-Z0-9_]*$ ]] || refuse "the task-vars name '$name' is not a name: a capital letter, then capitals, digits and _"
    [[ $val =~ ^([A-Za-z0-9._/@+,~][A-Za-z0-9._/@+,~-]*)?$ ]] || refuse "the task-vars value of $name is not plain: A-Z a-z 0-9 . _ / @ + , ~ and - (not first), no space, quote, \$, backtick or ;"
    case $seen in *"$nl$name$nl"*) refuse "the task-vars name $name is named twice" ;; esac
    seen+="$name$nl"
    n=$((n + 1))
    [ "$n" -le 16 ] || refuse "task-vars names more than 16 variables"
  done < <(lines "${1:-}")
}

# check_task_names refuses unless each of $2's lines is a task name; $1 names the input, for the message.
check_task_names() {
  local t
  while IFS= read -r t; do
    [[ $t =~ ^[A-Za-z0-9][A-Za-z0-9:._-]*$ ]] || refuse "the task '$t' of $1 is not a task name: a letter or digit, then letters, digits and . _ : -"
  done < <(lines "${2:-}")
}
