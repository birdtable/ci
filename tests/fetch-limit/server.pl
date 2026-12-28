#!/usr/bin/env perl
# A server that stalls, for tests/fetch-limit/lib.sh: perl server.pl <mode> <port file>.
# It listens on a free port of 127.0.0.1, writes the port to the file, and takes every connection:
#   silent    it sends nothing, ever
#   trickle   an HTTP answer's head, then 5 bytes a second: more than GitHub's keepalive, 5 bytes each 5 s
#   living    the head, then 4000 bytes a second for 4 s, then the end
# It ends itself after 60 s, whatever its caller does.
use strict;
use warnings;
use IO::Socket::INET;

my ($mode, $file) = @ARGV;
my %body = (silent => [], trickle => [5, 1, 60], living => [1000, 0.25, 16]);
die "server.pl: no mode\n" unless defined $file && $body{$mode};
alarm 60;
$SIG{PIPE} = 'IGNORE';
$SIG{CHLD} = 'IGNORE';
setpgrp(0, 0);
# Its own group alone: as pid 1, a container's first process, -$$ would be every process it may signal.
$SIG{TERM} = sub { $SIG{TERM} = "IGNORE"; kill "TERM", -$$ if $$ > 1; exit 0 };

my $server = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0, Proto => 'tcp', Listen => 5)
  or die "server.pl: $@\n";
open(my $out, '>', "$file.new") or die "server.pl: $!\n";
print $out $server->sockport, "\n";
close $out;
rename "$file.new", $file or die "server.pl: $!\n";

my @held;
while (1) {
  my $client = $server->accept or next;
  if ($mode eq 'silent') { push @held, $client; next }
  my $child = fork;
  die "server.pl: $!\n" unless defined $child;
  next if $child;
  $SIG{TERM} = "DEFAULT";
  alarm 60;
  while (my $line = <$client>) { last if $line =~ /^\r?\n$/ }
  $client->autoflush(1);
  print $client "HTTP/1.1 200 OK\r\nContent-Type: application/x-git-upload-pack-advertisement\r\nConnection: close\r\n\r\n";
  my ($bytes, $wait, $times) = @{ $body{$mode} };
  for (1 .. $times) {
    print $client 'x' x $bytes or last;
    select undef, undef, undef, $wait;
  }
  exit 0;
}
