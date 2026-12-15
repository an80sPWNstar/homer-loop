#!/usr/bin/env perl
# Tests both editions against the same cases. Run: prove tests/
# The Node edition is skipped (not failed) when node is not installed.
use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;
use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use JSON::PP ();
require "$FindBin::Bin/lib.pl";
our ($JSON, $TMP);

binmode Test::More->builder->$_, ':encoding(UTF-8)' for qw(output failure_output todo_output);
sub np { $_[0] eq "node" ? native_path($_[1]) : $_[1] }
my $root  = "$FindBin::Bin/..";
my $cases = slurp_json("$FindBin::Bin/cases.json");
my $have_node = !system($^O eq 'MSWin32' ? 'node --version >NUL 2>&1' : 'node --version >/dev/null 2>&1');

my %ed = (
    perl => { dir => catfile($root, qw(plugins homer-loop scripts)),      run => [$^X], ext => 'pl' },
    node => { dir => catfile($root, qw(plugins homer-loop-node scripts)), run => ['node'], ext => 'js' },
);

# Each edition's verdict for every shared case, computed by the edition itself.
sub verdicts {
    my ($name) = @_;
    my $e = $ed{$name};
    my $list = [ (map { { text => $_ } } @{ $cases->{caught} }, @{ $cases->{pass} }),
                 (map { { text => $_->{text}, turn => { last_error => $_->{last_error} ? 1 : 0 } } } @{ $cases->{turn} }) ];
    my $in = catfile($TMP, "cases-$name.json");
    open my $f, '>:raw', $in or die; print $f $JSON->encode($list); close $f;
    my $code = $name eq 'perl'
        ? q{use lib shift; use HomerLoop qw(load_rules find_gaps); use JSON::PP; local $/; open my $f,'<:raw',shift; my $l=decode_json(<$f>); my $r=load_rules(); print encode_json([map { scalar(()=find_gaps($r,$_->{text},$_->{turn})) } @$l]);}
        : q{const [,dir,file]=process.argv; const H=require(dir+'/homer-loop.js'); const r=H.loadRules(); const l=JSON.parse(require('fs').readFileSync(file,'utf8')); process.stdout.write(JSON.stringify(l.map(c=>H.findGaps(r,c.text,c.turn||null).length)));};
    my @argv = $name eq 'perl' ? ($^X, '-e', $code, $e->{dir}, $in) : ('node', '-e', $code, '--', $e->{dir}, $in);
    splice @argv, 3, 1 if $name eq 'node';   # node -e CODE DIR FILE
    open my $p, '-|', @argv or die "run $name: $!";
    local $/; my $o = <$p>; close $p;
    return $JSON->decode($o);
}

for my $name (qw(perl node)) {
    SKIP: {
        skip 'node not installed', 1 if $name eq 'node' && !$have_node;
        subtest "$name edition" => sub {
            my $e = $ed{$name};
            my $v = verdicts($name);
            my $i = 0;
            ok($v->[$i++] > 0, "caught: $_") for @{ $cases->{caught} };
            is($v->[$i++], 0, "passes: $_") for @{ $cases->{pass} };
            for my $t (@{ $cases->{turn} }) {
                is($v->[$i++] > 0 ? 1 : 0, $t->{caught} ? 1 : 0, "turn: '$t->{text}' last_error=" . ($t->{last_error} ? 1 : 0));
            }

            my @hook = (@{ $e->{run} }, catfile($e->{dir}, "stop-check.$e->{ext}"));
            my %env  = (CLAUDE_CONFIG_DIR => tempdir(CLEANUP => 1));
            my $out = run_hook(\@hook, { session_id => "$name-a", last_assistant_message => "| x | \x{2014} |", stop_hook_active => JSON::PP::false }, %env);
            is($out && $out->{decision}, 'block', 'blocks a gappy reply');
            is(run_hook(\@hook, { session_id => "$name-b", last_assistant_message => 'All measured: 40.2 tok/s.' }, %env), undef, 'lets a clean reply through');
            ok(run_hook(\@hook, { session_id => "$name-c", transcript_path => np($name, transcript(user_msg('go'), say_msg('not checked'))) }, %env), 'falls back to the transcript');
            ok(run_hook(\@hook, { session_id => "$name-e", last_assistant_message => 'All good.',
                transcript_path => np($name, transcript(user_msg('go'), tool_msg(), result_msg(1), say_msg('All good.'))) }, %env), 'catches an ignored failed tool call');
            my $s = "$name-d";
            ok(run_hook(\@hook, { session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::false }, %env), 'bounce 1');
            ok(run_hook(\@hook, { session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::true }, %env), 'bounce 2');
            is(run_hook(\@hook, { session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::true }, %env), undef, 'gives up after two bounces');
            is(run_hook(\@hook, { session_id => "$name-f", last_assistant_message => 'not checked' }, %env, HOMER_LOOP => 'off'), undef, 'HOMER_LOOP=off disables it');

            my $why = run_hook(\@hook, { session_id => "$name-h", last_assistant_message => "Unresolved: Node on macOS. The VM has no Node, and installing it would change your VM." }, %env);
            like($why && $why->{reason}, qr/fixable excuse/, 'a fixable Unresolved excuse is sent back');
            my $vague = run_hook(\@hook, { session_id => "$name-i", last_assistant_message => 'Unresolved: macOS.' }, %env);
            like($vague && $vague->{reason}, qr/vague unresolved/, 'a vague Unresolved line is sent back');
            my $remind = run_cmd([@{ $e->{run} }, catfile($e->{dir}, "remind.$e->{ext}")], $TMP);
            like($remind, qr/^homer-loop: before you report/, 'reminder prints');
            like($remind, qr/left it.*left as is.*cosmetic.*didn't bother/s, 'reminder names the leftovers');

            # Bounce counters live under the user's config dir, not the shared temp dir.
            my $bf = $name eq 'perl'
                ? do { require "$FindBin::Bin/../plugins/homer-loop/scripts/HomerLoop.pm"; HomerLoop::bounce_file('sid-x') }
                : do { my $out = `node -e "console.log(require('./plugins/homer-loop-node/scripts/homer-loop.js').bounceFile('sid-x'))"`; chomp $out; $out };
            like($bf, qr/homer-loop[\/\\]bounces-sid-x\.count$/, 'bounce file is under the config dir');
            unlike($bf, qr{[\/\\]Temp[\/\\]|[\/\\]tmp[\/\\]}, 'bounce file is not in the shared temp dir');

            my @ctl  = (@{ $e->{run} }, catfile($e->{dir}, "homer-ctl.$e->{ext}"));
            my $proj = tempdir(CLEANUP => 1);
            like(run_cmd([@ctl, 'status'], $proj, %env), qr/homer-loop: ON.*Replies checked: 7\s+Caught half-assing: 6/s, 'status counts replies (bounces excluded)');
            like(run_cmd([@ctl, 'off'], $proj, %env), qr/OFF for this project/, '/homer-off');
            ok(-e catfile($proj, '.claude', 'homer-loop.off'), 'off writes the project switch');
            is(run_hook(\@hook, { session_id => "$name-g", cwd => np($name, $proj), last_assistant_message => 'not checked' }, %env), undef, 'project switch disables the hook');
            like(run_cmd([@ctl, 'status'], $proj, %env), qr/OFF \(project switch\)/, 'status shows the switch');
            like(run_cmd([@ctl, 'on'], $proj, %env), qr/ON for this project/, '/homer-on');
            ok(!-e catfile($proj, '.claude', 'homer-loop.off'), 'on removes the project switch');
        };
    }
}

done_testing();
