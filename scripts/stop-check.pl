#!/usr/bin/env perl
# homer-loop Stop hook: catches a final reply that hands back gaps
# (blank table cells, "not checked", "should work", "want me to check?", ...)
# and sends Claude back to close them before the turn ends.
# Core Perl only (JSON::PP, File::Spec): ships with macOS, Linux and Git for Windows.
use strict;
use warnings;
use utf8;
use JSON::PP ();
use File::Spec;

my $MAX_BOUNCES = 2;    # per reply; Claude Code also caps repeated Stop blocks

my %TABLE_BLANKS = map { $_ => 1 } (
    "\x{2014}", "\x{2013}", '-', '--', '?', '??', "\x{2026}", '...', 'n/a', 'na', 'tbd', 'tba',
    'unknown', 'pending', 'unclear', 'not measured', 'not checked', 'not run', 'not tested',
);

my @PHRASES = (
    [ 'unverified',  qr/\bnot (?:yet )?(?:checked|verified|tested|measured|confirmed|run)\b/i ],
    [ 'unverified',  qr/\bun(?:verified|tested|checked|measured|confirmed)\b/i ],
    [ 'unverified',  qr/\b(?:I|we)(?:'ve)? (?:didn'?t|did not|haven'?t|have not|never) (?:check|test|verify|measure|run|confirm|look)\b/i ],
    [ 'hedge',       qr/\bshould (?:now )?(?:work|pass|be fine|be ok(?:ay)?|be good|be ready|be working|fix it|compile|build|do it)\b/i ],
    [ 'hedge',       qr/\b(?:probably|likely) (?:works|work|fine|ok(?:ay)?|correct|passes|fixed|the (?:cause|issue|problem))\b/i ],
    [ 'hedge',       qr/\b(?:seems|appears) to (?:work|pass|be (?:fine|working|ok(?:ay)?))\b/i ],
    [ 'hedge',       qr/\b(?:I(?:'m| am) assuming|I assume|presumably|I'?d guess|my guess|ballpark|in theory|theoretically|IIRC|if I (?:recall|remember)|as far as I (?:know|can tell))\b/i ],
    [ 'hedge',       qr/\b(?:rough|my) estimate\b|\bI estimate\b/i ],
    [ 'skipped',     qr/\b(?:I )?skipp(?:ed|ing) (?:it|that|this|the (?:check|test|step|build|verification))\b/i ],
    [ 'skipped',     qr/\bleft (?:it |that )?for later\b|\bTODO later\b|\bI'?ll (?:check|verify|test|look into) (?:that |it )?later\b/i ],
    [ 'handed back', qr/\byou (?:can|could|may want to|might want to|should|'?ll want to|need to) (?:run|check|verify|test|confirm|measure)\b/i ],
    [ 'handed back', qr/\blet me know if (?:it|that|this) (?:works|doesn'?t|fails|breaks)\b/i ],
    [ 'handed back', qr/\b(?:want me to|should I|shall I|I can|I could|happy to)\s+(?:\w+\s+){0,3}?(?:check|verify|measure|test|confirm|look (?:into|at)|re-?run|benchmark|find out|investigate)\b/i ],
);

# Asking to keep going is quitting early, unless the next step is outward-facing or destructive.
my $ASK_TO_CONTINUE = qr/\b(?:want me to|should I|shall I|do you want me to)\s+(?:\w+\s+){0,2}?(?:continue|keep going|proceed|go ahead|finish|carry on|do (?:the rest|that|it))\b/i;
my $OUTWARD   = qr/\b(?:post|push|publish|merge|delete|remove|send|email|buy|pay|deploy|release|reboot|shut ?down|restart|stop|drop|overwrite|force)\b/i;
my $ERROR_ACK = qr/\b(?:error|fail|failed|failure|couldn'?t|could not|didn'?t work|unresolved|broke|crash)/i;
my $UNRESOLVED = qr/^\s*[-*]?\s*\**unresolved\**\s*:/i;

sub scrub {
    my ($text) = @_;
    $text =~ s/```.*?```//gs;                         # fenced code
    $text =~ s/`[^`\n]*`//g;                          # inline code
    $text =~ s/"[^"\n]*"|\x{201c}[^\x{201d}\n]*\x{201d}//g;   # quoted phrases are mentions, not claims
    return join "\n", grep { !/^\s*>/ && !/$UNRESOLVED/ } split /\n/, $text;
}

sub find_gaps {
    my ($text, $turn) = @_;
    my @hits;
    my @excuses = map { lc } grep { /$UNRESOLVED/ } split /\n/, $text;
    for my $line (split /\n/, scrub($text)) {
        (my $t = $line) =~ s/^\s+|\s+$//g;
        next if $t eq '';
        if ($t =~ /^\|/ && $t !~ /^\|[\s:|-]+\|?$/) {
            (my $row = $t) =~ s/^\||\|$//g;
            my @cells = map { (my $c = lc $_) =~ s/\*//g; $c =~ s/^\s+|\s+$//g; $c } split /\|/, $row;
            my $label = $cells[0] // '';
            my $excused = $label ne '' && grep { index($_, $label) >= 0 } @excuses;
            push @hits, 'blank table cell: ' . substr($t, 0, 120)
                if !$excused && grep { $TABLE_BLANKS{$_} } @cells;
            next;
        }
        my $found = 0;
        for my $rule (@PHRASES) {
            my ($kind, $re) = @$rule;
            if ($t =~ /($re)/) { push @hits, qq{$kind: "$1" in: } . substr($t, 0, 120); $found = 1; last }
        }
        if (!$found && $t =~ /($ASK_TO_CONTINUE)/ && $t !~ $OUTWARD) {
            push @hits, qq{quit early: "$1" in: } . substr($t, 0, 120);
        }
    }
    if ($turn && $turn->{last_error} && $text !~ $ERROR_ACK) {
        push @hits, 'ignored error: the last tool call this turn failed and the reply does not mention it';
    }
    return @hits;
}

sub read_lines {
    my ($path) = @_;
    open my $fh, '<:encoding(UTF-8)', $path or return ();
    my @lines = <$fh>;
    close $fh;
    return @lines;
}

sub is_real_prompt {
    my ($e) = @_;
    return 0 if $e->{isMeta};
    my $c = $e->{message} && $e->{message}{content};
    return 1 if defined $c && !ref $c;
    return 0 unless ref $c eq 'ARRAY';
    return 0 if grep { ($_->{type} // '') eq 'tool_result' } @$c;
    return scalar grep { ($_->{type} // '') eq 'text' } @$c;
}

# Fallback when the Stop input has no last_assistant_message: assistant text after the last tool call.
sub final_reply_text {
    my ($path) = @_;
    my @texts;
    for my $line (reverse read_lines($path)) {
        next unless $line =~ /\S/;
        my $e = eval { JSON::PP->new->decode($line) } or next;
        my $c = $e->{message} && $e->{message}{content};
        last if ($e->{type} // '') eq 'user';
        next unless ($e->{type} // '') eq 'assistant' && ref $c eq 'ARRAY';
        last if grep { ($_->{type} // '') eq 'tool_use' } @$c;
        unshift @texts, map { $_->{text} } grep { ($_->{type} // '') eq 'text' } @$c;
    }
    return join "\n", @texts;
}

# Whether the last tool result since the user's last real prompt was an error.
sub turn_stats {
    my ($path) = @_;
    my $last_error;
    for my $line (reverse read_lines($path)) {
        next unless $line =~ /\S/;
        my $e = eval { JSON::PP->new->decode($line) } or next;
        next unless ($e->{type} // '') eq 'user';
        my $c = $e->{message} && $e->{message}{content};
        if (ref $c eq 'ARRAY' && grep { ($_->{type} // '') eq 'tool_result' } @$c) {
            my @r = grep { ($_->{type} // '') eq 'tool_result' } @$c;
            $last_error = $r[-1]{is_error} ? 1 : 0 unless defined $last_error;
            next;
        }
        last if is_real_prompt($e);
    }
    return { last_error => $last_error ? 1 : 0 };
}

sub disabled {
    my ($input) = @_;
    return 1 if lc($ENV{HOMER_LOOP} // '') eq 'off';
    my $cwd = $input->{cwd} // '.';
    return -e File::Spec->catfile($cwd, '.claude', 'homer-loop.off');
}

sub main {
    binmode STDIN;
    my $raw = do { local $/; <STDIN> } // '';
    my $input = eval { JSON::PP->new->utf8->decode($raw) } || {};
    return if disabled($input);

    my $text = defined $input->{last_assistant_message} && !ref $input->{last_assistant_message}
        ? $input->{last_assistant_message}
        : final_reply_text($input->{transcript_path} // '');
    return if !defined $text || $text eq '';

    (my $sid = $input->{session_id} // 'x') =~ s/[^\w-]//g;
    my $file = File::Spec->catfile(File::Spec->tmpdir, "homer-loop-$sid.count");
    my $bounces = 0;
    if ($input->{stop_hook_active} && open my $in, '<', $file) { $bounces = int(<$in> // 0); close $in }

    my @hits = find_gaps($text, $input->{transcript_path} ? turn_stats($input->{transcript_path}) : undef);
    if (!@hits || $bounces >= $MAX_BOUNCES) { unlink $file; return }

    if (open my $out, '>', $file) { print $out $bounces + 1; close $out }
    my $n = @hits;
    my $list = join "\n", map { "- $_" } @hits[0 .. ($n > 8 ? 7 : $n - 1)];
    my $reason = "D'oh! homer-loop: your reply hands back $n gap(s):\n$list\n\n"
        . 'For each one: if your tools can close it (read the log, run the test, rebuild, measure), do that now and rewrite the reply with the real result. '
        . 'If it truly cannot be closed, put it on its own line starting with "Unresolved:" and give the reason and what it would take. '
        . 'Do not just reword the gap to get past this check.';
    binmode STDOUT;
    print JSON::PP->new->utf8->canonical->encode({
        decision      => 'block',
        reason        => $reason,
        systemMessage => sprintf("D'oh! homer-loop caught %d gap(s); sending Claude back (%d/%d).", $n, $bounces + 1, $MAX_BOUNCES),
    });
}

main() unless caller;
1;
