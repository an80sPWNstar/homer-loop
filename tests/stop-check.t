#!/usr/bin/env perl
# Run: prove tests/   (or: perl tests/stop-check.t)
use strict;
use warnings;
use utf8;
use Test::More;
use JSON::PP ();
use File::Spec;
use File::Temp qw(tempdir);
use FindBin;
use IPC::Open2;

binmode Test::More->builder->$_, ':encoding(UTF-8)' for qw(output failure_output todo_output);
my $script = File::Spec->catfile($FindBin::Bin, '..', 'scripts', 'stop-check.pl');
require $script;

my $json = JSON::PP->new->utf8->canonical;
my $dir  = tempdir(CLEANUP => 1);
my $n    = 0;

sub transcript {
    my $f = File::Spec->catfile($dir, 't' . ++$n . '.jsonl');
    open my $fh, '>:raw', $f or die $!;
    print $fh $json->encode($_), "\n" for @_;
    close $fh;
    return $f;
}
sub user   { { type => 'user', message => { role => 'user', content => $_[0] } } }
sub say_   { { type => 'assistant', message => { role => 'assistant', content => [ { type => 'text', text => $_[0] } ] } } }
sub tool   { { type => 'assistant', message => { role => 'assistant', content => [ { type => 'tool_use', id => 't1', name => 'Bash', input => {} } ] } } }
sub result { { type => 'user', message => { role => 'user', content => [ { type => 'tool_result', tool_use_id => 't1', content => 'x', is_error => ($_[0] ? JSON::PP::true : JSON::PP::false) } ] } } }

sub run_hook {
    my ($input, %env) = @_;
    local @ENV{ keys %env } = values %env;
    my $pid = open2(my $out, my $in, $^X, $script);
    binmode $in; binmode $out;
    print $in $json->encode($input);
    close $in;
    local $/;
    my $o = <$out> // '';
    waitpid $pid, 0;
    return $o eq '' ? undef : $json->decode($o);
}

# --- detector ---
my @h = find_gaps("| Box | Speed |\n|---|---|\n| rtx | \x{2014} |\n| tesla | 28.7 |");
is(scalar @h, 1, 'blank table cell is caught');
like($h[0], qr/blank table cell/, 'reported as a blank cell');

is(scalar(find_gaps("| a | b |\n|:--|--:|\n| 1 | 2 |")), 0, 'filled table and separator rows pass');

for my $s ('That should work now.', 'I did not check the log.', "We haven't run it.", 'Speeds: not measured yet.',
           'It probably works.', 'Presumably fine.', 'You can run the tests to confirm.', 'Want me to check the log?',
           'Should I continue with the rest?', 'Let me know if it works.') {
    ok(scalar(find_gaps($s)) >= 1, "caught: $s");
}
for my $s ('Tesla is not running Flash.', 'Ran it: 34/34 pass.', 'The run should finish by 13:05.',
           'Build: 688/688, 0 errors.', "They haven't run it on their cards.", 'It flags "should work" and "probably".',
           'Should I push it to GitHub?', 'Want me to delete the old branch?') {
    is(scalar(find_gaps($s)), 0, "passes: $s");
}
is(scalar(find_gaps("```\nshould work\n```\n> I did not check\n`not checked`\nUnresolved: run 3 not run yet; finishes 13:05.")),
   0, 'code, quotes and Unresolved lines are exempt');
is(scalar(find_gaps("| Box | Speed |\n|---|---|\n| rtx | \x{2014} |\nUnresolved: rtx speed; the box is offline.")),
   0, 'blank cell named in an Unresolved line is excused');
is(scalar(find_gaps("| Box | Speed |\n|---|---|\n| rtx | \x{2014} |\nUnresolved: something else.")),
   1, 'blank cell not named in an Unresolved line still counts');

# --- transcript reading ---
is(final_reply_text(transcript(user('go'), say_('should work'), tool(), result(0), say_('Ran it: 5/5 pass.'))),
   'Ran it: 5/5 pass.', 'only the final reply after the last tool call is read');
is(turn_stats(transcript(user('go'), tool(), result(1), say_('Done.')))->{last_error}, 1, 'last failed tool call is seen');
is(turn_stats(transcript(user('go'), tool(), result(1), tool(), result(0), say_('Done.')))->{last_error}, 0, 'a recovered error is not flagged');
ok(scalar(find_gaps('All good.', { last_error => 1 })) == 1, 'ignored error is caught');
is(scalar(find_gaps('The build failed with an error.', { last_error => 1 })), 0, 'acknowledged error passes');

# --- the hook end to end ---
my $out = run_hook({ session_id => 'pt-a', last_assistant_message => "| x | \x{2014} |", stop_hook_active => JSON::PP::false });
is($out && $out->{decision}, 'block', 'hook blocks a gappy reply (last_assistant_message)');
is(run_hook({ session_id => 'pt-b', last_assistant_message => 'All measured: 40.2 tok/s.' }), undef, 'hook lets a clean reply through');
ok(run_hook({ session_id => 'pt-c', transcript_path => transcript(user('go'), say_('not checked')) }), 'hook falls back to the transcript');

my $s = 'pt-d';
ok(run_hook({ session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::false }), 'bounce 1');
ok(run_hook({ session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::true }), 'bounce 2');
is(run_hook({ session_id => $s, last_assistant_message => 'not checked', stop_hook_active => JSON::PP::true }), undef, 'gives up after two bounces');

is(run_hook({ session_id => 'pt-e', last_assistant_message => 'not checked' }, HOMER_LOOP => 'off'), undef, 'HOMER_LOOP=off disables it');

done_testing();
