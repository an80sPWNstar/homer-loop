#!/usr/bin/env perl
# Fails when a plugin's copy of a shared file is stale. Fix with: perl tools/sync.pl
use strict;
use warnings;
use Test::More;
use FindBin;
use File::Spec::Functions qw(catfile);

my $root = "$FindBin::Bin/..";
my %run = (
    'homer-loop'      => 'perl "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.pl"',
    'homer-loop-node' => 'node "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.js"',
);
sub slurp { open my $f, '<:raw', $_[0] or return ''; local $/; my $s = <$f>; close $f; $s }

for my $p (sort keys %run) {
    my $dir = catfile($root, 'plugins', $p);
    is(slurp(catfile($dir, 'rules.json')), slurp(catfile($root, 'shared', 'rules.json')), "$p rules.json is current");
    is(slurp(catfile($dir, qw(skills homer-loop SKILL.md))), slurp(catfile($root, 'shared', 'SKILL.md')), "$p SKILL.md is current");
    for my $c (qw(homer-on homer-off homer-status)) {
        (my $want = slurp(catfile($root, 'shared', 'commands', "$c.md"))) =~ s/\{\{RUN\}\}/$run{$p}/g;
        is(slurp(catfile($dir, 'commands', "$c.md")), $want, "$p $c.md is current");
    }
    next unless $p eq q(homer-loop-node);   # check-draft.js is Node, so only the Node edition carries it
    ok(-e catfile($root, qw(shared check-draft.js)), "shared check-draft.js exists");
    is(slurp(catfile($dir, qw(scripts check-draft.js))), slurp(catfile($root, qw(shared check-draft.js))), "$p check-draft.js is current");
}
done_testing();
