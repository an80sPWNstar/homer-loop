#!/usr/bin/env perl
# Build homer-loop-chat.zip for claude.ai and Claude desktop chat (skills upload).
# Usage: perl tools/build-chat.pl [OUTDIR]   (default: dist/). Run perl tools/sync.pl first.
use strict;
use warnings;
use FindBin;
use File::Spec::Functions qw(catfile);
use File::Path qw(make_path);
use IO::Compress::Zip qw(zip $ZipError);
use POSIX ();

# Zip entry times are stored as local time: pin UTC so every machine builds the same bytes.
$ENV{TZ} = q(UTC);
POSIX::tzset();

my $root = "$FindBin::Bin/..";
my $out = shift // catfile($root, 'dist');
make_path($out);

sub slurp { open my $f, '<:raw', $_[0] or die "$_[0]: $!"; local $/; my $s = <$f>; close $f; $s }

my @entries = (
    ['homer-loop/SKILL.md', catfile($root, 'shared', 'SKILL.md')],
    ['homer-loop/rules.json', catfile($root, 'shared', 'rules.json')],
    ['homer-loop/scripts/check-draft.js', catfile($root, 'shared', 'check-draft.js')],
    ['homer-loop/scripts/homer-loop.js', catfile($root, 'plugins', 'homer-loop-node', 'scripts', 'homer-loop.js')],
);

for my $e (@entries) {
    my ($name, $src) = @$e;
    die "missing $src\n" unless -f $src;
}

my $zipfile = catfile($out, 'homer-loop-chat.zip');
my $z;
for my $e (@entries) {
    my ($name, $src) = @$e;
    my $data = slurp($src);
    if ($z) { $z->newStream(Name => $name, Method => 8, Time => 1704067200) or die $ZipError }
    else    { $z = IO::Compress::Zip->new($zipfile, Name => $name, Method => 8, Time => 1704067200) or die $ZipError }
    $z->print($data);
}
$z->close;
print "$zipfile\n";
