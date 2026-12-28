#!/usr/bin/perl
# session.pl <seconds> <command ...>: run the command, and end everything it started.
# In place of timeout(1), which macOS does not have. The command gets a process group of
# its own. The whole group ends at the time limit, on the signal to stop, and when the
# command is over: what is left then, such as a server for a test, would disturb the
# next session. Exits like the command: with 142 at the time limit, and 143 when stopped.
use strict;
use warnings;
use POSIX ":sys_wait_h";

my $limit = shift @ARGV;
my $end = 0;
$SIG{$_} = sub { $end ||= 143 } for qw(TERM INT HUP);

my $child = fork;
die "cannot start: $!\n" unless defined $child;
if (!$child) {
  $SIG{$_} = "DEFAULT" for qw(TERM INT HUP);
  setpgrp(0, 0);
  exec @ARGV or die "$ARGV[0]: $!\n";
}
setpgrp($child, $child);   # whichever of the two comes first

# Look often instead of waiting: a signal between two lines would be missed.
my ($status, $over) = (0, 0);
my $until = time + $limit;
until ($end || $over) {
  $end = 142 if time >= $until;
  my $done = waitpid $child, WNOHANG;
  if ($done == $child) { ($status, $over) = ($?, 1) }
  elsif ($done == -1) { $over = 1 }
  else { select undef, undef, undef, 0.2 }
}

# A while to finish, then without asking
kill TERM => -$child;
for (1 .. 25) {
  waitpid $child, WNOHANG;
  last unless kill 0 => -$child;
  select undef, undef, undef, 0.2;
}
kill KILL => -$child;
exit $end if $end;
exit($status & 127 ? 128 + ($status & 127) : $status >> 8);
