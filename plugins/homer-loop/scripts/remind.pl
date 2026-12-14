#!/usr/bin/env perl
# homer-loop UserPromptSubmit hook: a short standing reminder (~80 tokens).
use strict;
use warnings;
use FindBin;
use lib $FindBin::Bin;
use HomerLoop qw(load_rules disabled);
use JSON::PP ();

my $raw   = do { local $/; <STDIN> } // '';
my $input = eval { JSON::PP->new->utf8->decode($raw) } || {};
exit 0 if disabled($input->{cwd});
binmode STDOUT, ':encoding(UTF-8)';
print load_rules()->{reminder}, "\n";
