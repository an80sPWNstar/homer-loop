#!/usr/bin/env perl
# Copy the shared files (rules, skill, commands) into both plugin editions.
# Run after editing anything in shared/. tests/sync.t fails if a copy is stale.
use strict;
use warnings;
use FindBin;
use File::Spec::Functions qw(catfile);
use File::Path qw(make_path);

my $root = "$FindBin::Bin/..";
my %run = (
    'homer-loop'      => 'perl "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.pl"',
    'homer-loop-node' => 'node "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.js"',
);
sub slurp { open my $f, '<:raw', $_[0] or die "$_[0]: $!"; local $/; my $s = <$f>; close $f; $s }
sub spew  { make_path((File::Spec->splitpath($_[0]))[1]); open my $f, '>:raw', $_[0] or die "$_[0]: $!"; print $f $_[1]; close $f }

for my $p (sort keys %run) {
    my $dir = catfile($root, 'plugins', $p);
    spew(catfile($dir, 'rules.json'), slurp(catfile($root, 'shared', 'rules.json')));
    spew(catfile($dir, 'skills', 'homer-loop', 'SKILL.md'), slurp(catfile($root, 'shared', 'SKILL.md')));
    for my $c (qw(homer-on homer-off homer-status)) {
        (my $md = slurp(catfile($root, 'shared', 'commands', "$c.md"))) =~ s/\{\{RUN\}\}/$run{$p}/g;
        spew(catfile($dir, 'commands', "$c.md"), $md);
    }
    spew(catfile($dir, 'scripts', 'check-draft.js'), slurp(catfile($root, 'shared', 'check-draft.js')))
        if $p eq 'homer-loop-node';   # Node script: only the Node edition carries it
    print "synced $p\n";
}
