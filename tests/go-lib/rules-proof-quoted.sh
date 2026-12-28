# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A checkout of the caller in job gate is seen with its uses: in quotes: a second one, before the step gate, is red
# in either quotes, and the one checkout there is may be written in them.
wf=.github/workflows/go-lib.yml
quoted() { # $1 the quote, $2 the copy with a second checkout, $3 the copy with the one checkout in quotes
  mkdir -p "$work"
  Q=$1 perl -0777 -ne '/\n  gate:\n/ or exit 1; my ($head, $job) = ($`, $& . $'\'');
    $job =~ /uses: (actions\/checkout@[0-9a-f]+)/ or exit 1; my $step = "      - name: early\n        uses: $ENV{Q}$1$ENV{Q}\n        with:\n          persist-credentials: false\n";
    $job =~ s/(      - name: gate\n)/$step$1/ or exit 1; print $head, $job' "$CI/$wf" >"$work/$2" ||
    fail "quoted: no checkout and no step gate in job gate of $wf"
  Q=$1 perl -0777 -ne '/\n      - name: check out the caller\n        if: needs.changes.outputs.full == .true.\n        uses: / or exit 1;
    my ($head, $rest) = ($` . $&, $'\''); $head =~ /\n  gate:\n/ or exit 1;
    $rest =~ s/\A(actions\/checkout@[0-9a-f]+)/$ENV{Q}$1$ENV{Q}/ or exit 1; print $head, $rest' "$CI/$wf" >"$work/$3" ||
    fail "quoted: the checkout of the caller is not in job gate of $wf"
}
check() {
  quoted "'" second.yml one.yml
  run go-lib/rules.sh WORKFLOW=second.yml PROFILE=go-lib
  want_exit 1
  want_says 'job gate: it has not one step gate, one step proof and one checkout of the caller'
  run go-lib/rules.sh WORKFLOW=one.yml PROFILE=go-lib
  want_not_says 'job gate: '
  quoted '"' second.yml one.yml
  run go-lib/rules.sh WORKFLOW=second.yml PROFILE=go-lib
  want_exit 1
  want_says 'job gate: it has not one step gate, one step proof and one checkout of the caller'
  run go-lib/rules.sh WORKFLOW=one.yml PROFILE=go-lib
  want_not_says 'job gate: '
}
break_file=go-lib/rules.sh
break_from='if (tolower(text[i]) ~ /uses:[ \t]*["\047]?actions'
break_to='if (tolower(text[i]) ~ /uses:[ \t]*actions'
