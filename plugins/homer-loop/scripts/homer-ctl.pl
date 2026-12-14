#!/usr/bin/env perl
# homer-loop control: on | off | status, for the project in the current folder.
use strict;
use warnings;
use FindBin;
use lib $FindBin::Bin;
use HomerLoop qw(disabled off_file read_stats stats_file);
use File::Basename qw(dirname);
use File::Path qw(make_path);
use POSIX qw(strftime);

binmode STDOUT, ':encoding(UTF-8)';
my $cmd = lc(shift // 'status');
my $off = off_file('.');

if ($cmd eq 'off') {
    make_path(dirname($off));
    open my $fh, '>', $off or die "homer-loop: cannot write $off: $!\n";
    print $fh "homer-loop is off for this project. Delete this file or run /homer-on to turn it back on.\n";
    close $fh;
    print "homer-loop is OFF for this project ($off). Homer is on his couch.\n";
}
elsif ($cmd eq 'on') {
    unlink $off if -e $off;
    my $why = disabled('.');
    print $why ? "Project switch cleared, but homer-loop is still off: $why.\n"
               : "homer-loop is ON for this project. Back to work, Homer.\n";
}
elsif ($cmd eq 'status') {
    my $why = disabled('.');
    my $s   = read_stats();
    printf "homer-loop: %s\n", $why ? "OFF ($why)" : 'ON';
    printf "Replies checked: %d   Caught half-assing: %d%s\n", $s->{checked}, $s->{caught},
        $s->{checked} ? sprintf(' (%.0f%%)', 100 * $s->{caught} / $s->{checked}) : '';
    my $k = $s->{kinds} || {};
    print 'By kind: ', join(', ', map { "$_ $k->{$_}" } sort { $k->{$b} <=> $k->{$a} } keys %$k), "\n" if %$k;
    for my $r (@{ $s->{recent} || [] }) {
        printf "- %s %s\n", strftime('%Y-%m-%d %H:%M', localtime $r->{at}), $r->{cwd};
        print "    $_\n" for @{ $r->{gaps} };
    }
    print 'Stats file: ', stats_file(), "\n";
}
else {
    print "usage: homer-ctl.pl on|off|status\n";
    exit 1;
}
