#!/usr/bin/env perl
# check-draft.js (the chat edition's checker) and the chat zip. Run: perl tests/check-draft.t
use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;
use File::Temp qw(tempdir);
use File::Path qw(make_path);
use IO::Uncompress::Unzip qw($UnzipError);

binmode Test::More->builder->$_, ':encoding(UTF-8)' for qw(output failure_output todo_output);

my $root = "$FindBin::Bin/..";
require "$FindBin::Bin/lib.pl";
our ($JSON, $TMP);

my $have_node = !system($^O eq 'MSWin32' ? 'node --version >NUL 2>&1' : 'node --version >/dev/null 2>&1');
plan skip_all => 'node not installed' unless $have_node;

my $cases  = slurp_json("$root/tests/cases.json");
my $script = native_path("$root/plugins/homer-loop-node/scripts/check-draft.js");
my $null   = $^O eq 'MSWin32' ? 'NUL' : '/dev/null';

# --- 1. caught cases ---
for my $text (@{ $cases->{caught} }) {
    my $tmp = "$TMP/draft.txt";
    open my $f, '>:raw', $tmp or die "open $tmp: $!";
    binmode $f, ':encoding(UTF-8)';
    print $f $text;
    close $f;
    my $out  = qx{node "$script" "@{[native_path($tmp)]}" 2>$null};
    my $code = $? >> 8;
    is($code, 1, "caught: $text");
    like($out, qr/^- /m, "caught output has gap lines: $text");
}

# --- 2. pass cases ---
for my $text (@{ $cases->{pass} }) {
    my $tmp = "$TMP/draft.txt";
    open my $f, '>:raw', $tmp or die "open $tmp: $!";
    binmode $f, ':encoding(UTF-8)';
    print $f $text;
    close $f;
    my $out  = qx{node "$script" "@{[native_path($tmp)]}" 2>$null};
    my $code = $? >> 8;
    is($code, 0, "passes: $text");
    like($out, qr/^homer-loop: clean/, "pass output is clean: $text");
}

# --- 3. stdin with - ---
{
    my $text = $cases->{caught}[0];
    my $tmp  = "$TMP/stdin-draft.txt";
    open my $f, '>:raw', $tmp or die "open $tmp: $!";
    binmode $f, ':encoding(UTF-8)';
    print $f $text;
    close $f;
    my $out  = qx{node "$script" - < "@{[native_path($tmp)]}" 2>$null};
    my $code = $? >> 8;
    is($code, 1, "stdin caught: $text");
}

# --- 4. no argument / missing file ---
{
    my $out  = qx{node "$script" 2>$null};
    my $code = $? >> 8;
    is($code, 2, 'no argument exits 2');
}
{
    my $out  = qx{node "$script" "/nonexistent/path/draft.txt" 2>$null};
    my $code = $? >> 8;
    is($code, 2, 'missing file exits 2');
}

# --- 5. build zip ---
my $dir = tempdir(CLEANUP => 1);
system($^X, "$root/tools/build-chat.pl", $dir);
is($? >> 8, 0, 'build-chat.pl succeeds');
my $zip = "$dir/homer-loop-chat.zip";
ok(-e $zip, 'zip file exists');

# --- 6. zip entries ---
my %ent;
{
    my $u = IO::Uncompress::Unzip->new($zip) or die $UnzipError;
    for (my $st = 1; $st > 0; $st = $u->nextStream) {
        my $name = $u->getHeaderInfo->{Name};
        local $/; my $body = <$u>;
        $ent{$name} = defined $body ? $body : '';
    }
}
is_deeply(
    [sort keys %ent],
    [sort qw(homer-loop/SKILL.md homer-loop/rules.json homer-loop/scripts/check-draft.js homer-loop/scripts/homer-loop.js)],
    'zip has exactly the chat files'
);

# --- 7. SKILL.md and rules.json match shared ---
{
    open my $f, '<:raw', "$root/shared/SKILL.md" or die "open shared/SKILL.md: $!";
    local $/; my $shared_skill = <$f>; close $f;
    is($ent{'homer-loop/SKILL.md'}, $shared_skill, 'zip SKILL.md matches shared/SKILL.md');
}
{
    open my $f, '<:raw', "$root/shared/rules.json" or die "open shared/rules.json: $!";
    local $/; my $shared_rules = <$f>; close $f;
    is($ent{'homer-loop/rules.json'}, $shared_rules, 'zip rules.json matches shared/rules.json');
}

# --- 8. extract and run from zip layout ---
{
    my $extract_dir = tempdir(CLEANUP => 1);
    make_path("$extract_dir/homer-loop/scripts");
    for my $name (keys %ent) {
        my $dest = "$extract_dir/$name";
        open my $f, '>:raw', $dest or die "open $dest: $!";
        print $f $ent{$name};
        close $f;
    }
    my $extracted_script = native_path("$extract_dir/homer-loop/scripts/check-draft.js");

    # first caught case
    my $text = $cases->{caught}[0];
    my $tmp  = "$TMP/extract-draft.txt";
    open my $f, '>:raw', $tmp or die "open $tmp: $!";
    binmode $f, ':encoding(UTF-8)';
    print $f $text;
    close $f;
    my $out  = qx{node "$extracted_script" "@{[native_path($tmp)]}" 2>$null};
    my $code = $? >> 8;
    is($code, 1, 'extracted script catches first caught case');

    # first pass case
    $text = $cases->{pass}[0];
    open $f, '>:raw', $tmp or die "open $tmp: $!";
    binmode $f, ':encoding(UTF-8)';
    print $f $text;
    close $f;
    $out  = qx{node "$extracted_script" "@{[native_path($tmp)]}" 2>$null};
    $code = $? >> 8;
    is($code, 0, 'extracted script passes first pass case');
}

done_testing();
