# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# The table cases' helpers, sourced by each; tests/cases.sh skips this file as a case.
table() { # $@ NAME=value over a plain call of table.sh, reading in/ and writing out/ in the work folder
  rm -rf "$work/out"
  run ref-against-base/table.sh IN=in OUT=out 'MARKER=^budget:$' 'END=^end$' TITLE='budget, ref against base' \
    REF=feature/x REF_SHA=1111111111111111111111111111111111111111 BASE=main \
    BASE_SHA=2222222222222222222222222222222222222222 RUN_URL=https://github.com/o/r/actions/runs/1 "$@"
}
side() { # $1 ref or base, $2 status (- for none), $3 saved (- for none), then the log's lines
  rm -rf "$work/in/$1"
  mkdir -p "$work/in/$1"
  [ "$2" = - ] || printf '%s\n' "$2" >"$work/in/$1/status"
  [ "$3" = - ] || printf '%s\n' "$3" >"$work/in/$1/saved"
  if [ "$#" -gt 3 ]; then printf '%s\n' "${@:4}" >"$work/in/$1/log"; fi
}
has() { # $1 a file of out/, $2 a line it must hold whole
  grep -qxF -- "$2" "$work/out/$1" || { fail "out/$1: want the line '$2'"; sed 's/^/      | /' "$work/out/$1"; }
}
has_not() { # $1 a file of out/, $2 text it must not hold
  ! grep -qF -- "$2" "$work/out/$1" || fail "out/$1: want no '$2'"
}
