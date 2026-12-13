# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2120,SC2154
# golden-head.sh: the branch's head on the caller's repository, read with git ls-remote, is exactly one
# refs/heads/<branch> commit, and its sha is the output. No such branch, a tag of that name, more than one
# ref, another ref than the one asked for, a name that is not a 40-hex commit and a failed ls-remote are
# each refused, naming the fault.
head_of() { # $@ NAME=value
  run go-lib/golden-head.sh BRANCH=feature/x "REPO_URL=$work" "$@"
}
check() {
  put README.md 'caller'
  c=$(commit_work 'first')
  in_work git update-ref refs/heads/feature/x "$c"
  in_work git update-ref refs/tags/tagged "$c"
  put README.md 'caller, later'
  d=$(commit_work 'second')
  in_work git update-ref refs/heads/other "$d"

  head_of
  want_exit 0
  want_out sha "$c"
  want_says "feature/x is at $c: the goldens are written at this commit"

  head_of BRANCH=other
  want_exit 0
  want_out sha "$d"

  head_of BRANCH=missing
  want_exit 1
  want_says 'refs/heads/missing is 0 refs on this repository, not one, so nothing runs'
  want_out sha '<unset>'

  # A tag is not a branch: the pattern is refs/heads/tagged alone.
  head_of BRANCH=tagged
  want_exit 1
  want_says 'refs/heads/tagged is 0 refs on this repository, not one'

  head_of REPO_URL="$work/nowhere"
  want_exit 1
  want_says 'golden-update: git ls-remote failed, so nothing runs'

  stub_cmd git 'printf "%s\trefs/heads/feature/x\n%s\trefs/heads/feature/x\n" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
  head_of
  want_exit 1
  want_says 'refs/heads/feature/x is 2 refs on this repository, not one'

  stub_cmd git 'printf "%s\trefs/heads/feature/y\n" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
  head_of
  want_exit 1
  want_says 'ls-remote gave refs/heads/feature/y, not refs/heads/feature/x'

  stub_cmd git 'printf "%s\trefs/heads/feature/x\n" AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
  head_of
  want_exit 1
  want_says "the head is not a commit's name"

  stub_cmd git 'exit 128'
  head_of
  want_exit 1
  want_says 'git ls-remote failed'
  rm -f "$stub/git"
}
break_file=go-lib/golden-head.sh
break_from='[ "$lines" -eq 1 ] ||'
break_to='[ "$lines" -ge 1 ] ||'
