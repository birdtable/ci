#!/usr/bin/env perl
# What a shell script does to git's low speed limit, for tests/fetch-limit/check.sh:
#   perl scripts.pl <root>
# On stdin a line for each text to read: "<file>", a script below <root>, or "<file><TAB><where><TAB><base64>",
# a run: of a workflow or an action.
# Prints "<file><TAB><what is wrong>" for each push without GIT_HTTP_LOW_SPEED_LIMIT=0 right before it, in the
# usual spellings (git push, git -C x push, git -c a=b push, gitauth push, bash -c "git push"), and for each
# other place that names the limit. A comment is neither, and the words of an echo or a refuse are no push, but
# for a $(command) in them.
# It reads text, not the shell's grammar, and it passes over these pushes, which are green:
#   git -C ${{ github.workspace }} push   an expression with spaces, unquoted, in a run:
#   git -C $(a $(b)) push                 a command substitution in another, unquoted
#   eval "git push"                       a quoted command after anything but -c
#   $GIT push                             a variable whose name has no git in small letters
use strict;
use warnings;
use MIME::Base64 qw(decode_base64);

my $gap = qr/(?:[ \t]|\\\n)+/;
my $word = qr/(?:\$\([^()]*\)|"(?:[^"\\]|\\.)*"|'[^']*'|\\.|[^\s"'\\;|&()])++/s;
my $git = qr/(?:"[^"\s]*git\w*\}?"|(?:\$\{?)?[\w.\/-]*git\w*\}?)/;
my $valued = qr/(?:-[cC]|--git-dir|--work-tree|--namespace|--config-env)/;
my $option = qr/(?:$valued$gap$word|(?!$valued$gap)-$word)/;
# Where a command may start: not inside a word or right after a quote, but for bash -c "git push".
my $start = qr/(?:(?<![\w"'\/.\$\{-])|(?<=c ["']))/;
my $push = qr/$start((?:[A-Za-z_]\w*=(?:$word)?$gap)*)$git(?:$gap$option)*${gap}(?:["'])?push(?![\w-])/;
my $off = qr/(?:^|\s)GIT_HTTP_LOW_SPEED_LIMIT=0\s/;

# The line of $1 that offset $2 is on: its number and its text.
sub line_at {
  my ($text, $at) = @_;
  my $n = 1 + (substr($text, 0, $at) =~ tr/\n//);
  my $line = (split /\n/, $text, -1)[$n - 1];
  $line =~ s/^\s+|\s+$//g;
  return "line $n: $line";
}

sub uncomment {
  my @lines = split /\n/, $_[0], -1;
  for my $line (@lines) {
    while ($line =~ /(?:^|\s)#/g) {
      my $before = substr($line, 0, $-[0]);
      next if ($before =~ tr/"//) % 2 || ($before =~ tr/'//) % 2;
      $line = $before;
      last;
    }
  }
  return join "\n", @lines;
}

# The words after an echo or a refuse, blanked up to the first command substitution, newlines kept.
sub unsaid {
  my $text = shift;
  $text =~ s{(?<![\w-])((?:echo|refuse)$gap)($word(?:$gap$word)*)}{
    my ($said, $words) = ($1, $2);
    my $keep = $words =~ /(\$\(|`)/ ? $-[1] : length $words;
    my $gone = substr($words, 0, $keep);
    $gone =~ s/[^\n]/ /g;
    $said . $gone . substr($words, $keep)
  }ge;
  return $text;
}

sub judge {
  my ($text, $say) = @_;
  $text = uncomment($text);
  my $commands = unsaid($text);
  while ($commands =~ /$push/g) {
    my ($vars, $end) = ($1, $+[0]);
    $say->("a push without GIT_HTTP_LOW_SPEED_LIMIT=0 before it, " . line_at($text, $end - 1)) unless $vars =~ $off;
  }
  # What is left when each push's own GIT_HTTP_LOW_SPEED_LIMIT=0 is blanked.
  (my $rest = $text) =~ s{$push}{ my ($all, $vars) = ($&, $1);
    $all =~ s/GIT_HTTP_LOW_SPEED_LIMIT=0/ ' ' x 26 /e if $vars =~ $off; $all }ge;
  while ($rest =~ /GIT_HTTP_LOW_SPEED|http\.lowSpeed/gi) {
    $say->("its text names git's low speed, and not to turn it off for a push, " . line_at($text, $-[0]));
  }
}

my $root = shift // die "usage: scripts.pl <root>\n";
while (my $line = <STDIN>) {
  chomp $line;
  my ($name, $where, $text) = split /\t/, $line, 3;
  if (defined $where) {
    judge(decode_base64($text), sub { print "$name\t$where: $_[0]\n" });
    next;
  }
  open(my $in, '<', "$root/$name") or die "scripts.pl: $root/$name: $!\n";
  my $script = do { local $/; <$in> };
  judge($script // '', sub { print "$name\t$_[0]\n" });
}
