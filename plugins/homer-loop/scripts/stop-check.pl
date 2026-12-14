#!/usr/bin/env perl
# homer-loop Stop hook: catches a final reply that hands back gaps
# (blank table cells, "not checked", "should work", "want me to check?", ...)
# and sends Claude back to close them before the turn ends.
# Core Perl only: ships with macOS, Linux and Git for Windows.
use strict;
use warnings;
use utf8;
use FindBin;
use lib $FindBin::Bin;
use HomerLoop qw(load_rules find_gaps final_reply_text turn_stats disabled record_stats bounce_file);
use JSON::PP ();
use File::Spec;

sub main {
    binmode STDIN;
    my $raw   = do { local $/; <STDIN> } // '';
    my $input = eval { JSON::PP->new->utf8->decode($raw) } || {};
    return if disabled($input->{cwd});

    my $rules = load_rules();
    my $text  = defined $input->{last_assistant_message} && !ref $input->{last_assistant_message}
        ? $input->{last_assistant_message}
        : final_reply_text($input->{transcript_path} // '');
    return if !defined $text || $text eq '';

    my $file    = bounce_file($input->{session_id});
    my $bounces = 0;
    if ($input->{stop_hook_active} && open my $in, '<', $file) { $bounces = int(<$in> // 0); close $in }

    my @hits = find_gaps($rules, $text, $input->{transcript_path} ? turn_stats($input->{transcript_path}) : undef);
    record_stats($input, \@hits) unless $input->{stop_hook_active};
    if (!@hits || $bounces >= $rules->{max_bounces}) { unlink $file; return }

    if (open my $out, '>', $file) { print $out $bounces + 1; close $out }
    my $n    = @hits;
    my $list = join "\n", map { "- $_" } @hits[ 0 .. ($n > 8 ? 7 : $n - 1) ];
    binmode STDOUT;
    print JSON::PP->new->utf8->canonical->encode({
        decision      => 'block',
        reason        => "D'oh! homer-loop: your reply hands back $n gap(s):\n$list\n\n$rules->{block_instructions}",
        systemMessage => sprintf("D'oh! homer-loop caught %d gap(s); sending Claude back (%d/%d).",
                                 $n, $bounces + 1, $rules->{max_bounces}),
    });
}

main() unless caller;
1;
