# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Each uses: is plain: the workflows and actions as they are keep it, and a copy of content.yml whose first
# checkout is written in any other form is red, naming the file and the line.
spelled() { # $1 the form, $2 what stands in place of "uses: <name>@<sha> # <version>"; NAME is <name>@<sha>
  local at
  mkdir -p "$work/spelled"
  cp "$CI/.github/workflows/go-lib.yml" "$work/spelled/"
  at=$(grep -nE 'uses: actions/checkout@[0-9a-f]' "$CI/.github/workflows/content.yml" | head -1 | cut -d: -f1)
  TO=$2 perl -0777 -pe 's/uses: (actions\/checkout@[0-9a-f]+)[^\n]*/my ($name, $to) = ($1, $ENV{TO}); $to =~ s{NAME}{$name}; $to/e or die "no checkout\n"' \
    "$CI/.github/workflows/content.yml" >"$work/spelled/content.yml" || fail "$1: content.yml has no checkout"
  run go-lib/rules.sh "WORKFLOW=spelled/go-lib.yml"
  want_exit 1
  want_says "rules: spelled/content.yml:$at: a uses: that is not plain"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0
  spelled "single quotes" "uses: 'NAME'"
  spelled "double quotes" 'uses: "NAME"'
  spelled "setup-go in quotes" 'uses: "actions/setup-go@v6"'
  spelled "a folded value" $'uses: >-\n          NAME'
  spelled "a literal value" $'uses: |-\n          NAME'
  spelled "a value on the next line" $'uses:\n          NAME'
  spelled "a quoted key" '"uses": NAME'
  spelled "a space before the colon" 'uses : NAME'
  spelled "an anchor" 'uses: &co NAME'
}
break_file=go-lib/rules.sh
break_from='  code !~ /^ *(- )?uses: [A-Za-z0-9_.]'
break_to='  0 && code !~ /^ *(- )?uses: [A-Za-z0-9_.]'
