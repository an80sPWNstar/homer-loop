#!/usr/bin/env perl
# homer-loop UserPromptSubmit hook: a short standing reminder (~80 tokens).
use strict;
use warnings;
use JSON::PP ();
use File::Spec;

local $/;
my $raw   = <STDIN> // '';
my $input = eval { JSON::PP->new->utf8->decode($raw) } || {};
my $off   = lc($ENV{HOMER_LOOP} // '') eq 'off'
    || -e File::Spec->catfile($input->{cwd} // '.', '.claude', 'homer-loop.off');
print 'homer-loop: before you report, close every gap your tools can close: no blank or "-" table cells, '
    . 'no "not checked/not run/should work/probably" claims, no "want me to check?" when you can just check, '
    . 'no skipped step or ignored error. Read the log, run the test, measure. Anything that truly cannot be '
    . 'closed goes on a line starting "Unresolved:" with the reason. A Stop hook checks the final reply.' . "\n"
    unless $off;
