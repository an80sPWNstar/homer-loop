package HomerLoop;
# Shared logic for the homer-loop hooks and commands. Core Perl only.
use strict;
use warnings;
use utf8;
use Exporter 'import';
use JSON::PP ();
use File::Spec;
use File::Basename qw(dirname);
use File::Path qw(make_path);
use Cwd qw(abs_path);

our @EXPORT_OK = qw(load_rules find_gaps scrub final_reply_text turn_stats disabled
                    record_stats read_stats stats_file bounce_file off_file);

my $ROOT = dirname(dirname(abs_path(__FILE__)));    # the plugin folder

sub load_rules {
    my $path = shift // File::Spec->catfile($ROOT, 'rules.json');
    open my $fh, '<:raw', $path or die "homer-loop: cannot read $path: $!";
    my $r = JSON::PP->new->utf8->decode(do { local $/; <$fh> });
    close $fh;
    $r->{_blanks} = { map { $_ => 1 } @{ $r->{table_blanks} } };
    $r->{_phrases} = [ map { [ $_->[0], qr/$_->[1]/i ] } @{ $r->{phrases} } ];
    $r->{"_$_"} = qr/$r->{$_}/i for qw(ask_to_continue outward error_ack cell_gap unresolved_why unresolved_needs unresolved_fixable unresolved_permission);
    $r->{_unresolved} = qr/$r->{unresolved}/im;
    return $r;
}

sub scrub {
    my ($r, $text) = @_;
    $text =~ s/```.*?```//gs;                                  # fenced code
    $text =~ s/`[^`\n]*`//g;                                   # inline code
    $text =~ s/"[^"\n]*"|\x{201c}[^\x{201d}\n]*\x{201d}//g;    # quoted phrases are mentions, not claims
    return join "\n", grep { !/^\s*>/ && !/$r->{_unresolved}/ } split /\n/, $text;
}

sub find_gaps {
    my ($r, $text, $turn) = @_;
    my @hits;
    my @excuses = map { lc } grep { /$r->{_unresolved}/ } split /\n/, $text;
    for my $u (grep { /$r->{_unresolved}/ } split /\n/, $text) {
        (my $body = $u) =~ s/$r->{_unresolved}//;
        my $show = substr($u =~ s/^\s+//r, 0, 120);
        if ($body =~ $r->{_unresolved_fixable} && $body !~ $r->{_unresolved_permission}) {
            push @hits, "fixable excuse: you can do this yourself; do it, or say it needs the user's OK and why, in: $show";
        }
        elsif ($body !~ $r->{_unresolved_why} || $body !~ $r->{_unresolved_needs}) {
            push @hits, "vague unresolved: say why it was not done and what it needs, in: $show";
        }
    }
    for my $line (split /\n/, scrub($r, $text)) {
        (my $t = $line) =~ s/^\s+|\s+$//g;
        next if $t eq '';
        if ($t =~ /^\|/ && $t !~ /^\|[\s:|-]+\|?$/) {
            (my $row = $t) =~ s/^\||\|$//g;
            my @cells = map { (my $c = lc $_) =~ s/\*//g; $c =~ s/^\s+|\s+$//g; $c } split /\|/, $row;
            my $label   = $cells[0] // '';
            my $excused = $label ne '' && grep { index($_, $label) >= 0 } @excuses;
            push @hits, 'blank table cell: ' . substr($t, 0, 120)
                if !$excused && grep { $r->{_blanks}{$_} || /$r->{_cell_gap}/ } @cells;
            next;
        }
        my $found = 0;
        for my $rule (@{ $r->{_phrases} }) {
            my ($kind, $re) = @$rule;
            if ($t =~ /($re)/) { push @hits, qq{$kind: "$1" in: } . substr($t, 0, 120); $found = 1; last }
        }
        if (!$found && $t =~ /($r->{_ask_to_continue})/ && $t !~ $r->{_outward}) {
            push @hits, qq{quit early: "$1" in: } . substr($t, 0, 120);
        }
    }
    if ($turn && $turn->{last_error} && $text !~ $r->{_error_ack}) {
        push @hits, 'ignored error: the last tool call this turn failed and the reply does not mention it';
    }
    return @hits;
}

sub _read_lines {
    my ($path) = @_;
    open my $fh, '<:encoding(UTF-8)', $path or return ();
    my @lines = <$fh>;
    close $fh;
    return @lines;
}

sub _type { $_[0]{type} // '' }

sub _is_real_prompt {
    my ($e) = @_;
    return 0 if $e->{isMeta};
    my $c = $e->{message} && $e->{message}{content};
    return 1 if defined $c && !ref $c;
    return 0 unless ref $c eq 'ARRAY';
    return 0 if grep { _type($_) eq 'tool_result' } @$c;
    return scalar grep { _type($_) eq 'text' } @$c;
}

# Fallback when the Stop input has no last_assistant_message: assistant text after the last tool call.
sub final_reply_text {
    my ($path) = @_;
    my @texts;
    for my $line (reverse _read_lines($path)) {
        next unless $line =~ /\S/;
        my $e = eval { JSON::PP->new->decode($line) } or next;
        my $c = $e->{message} && $e->{message}{content};
        last if _type($e) eq 'user';
        next unless _type($e) eq 'assistant' && ref $c eq 'ARRAY';
        last if grep { _type($_) eq 'tool_use' } @$c;
        unshift @texts, map { $_->{text} } grep { _type($_) eq 'text' } @$c;
    }
    return join "\n", @texts;
}

# Whether the last tool result since the user's last real prompt was an error.
sub turn_stats {
    my ($path) = @_;
    my $last_error;
    for my $line (reverse _read_lines($path)) {
        next unless $line =~ /\S/;
        my $e = eval { JSON::PP->new->decode($line) } or next;
        next unless _type($e) eq 'user';
        my $c = $e->{message} && $e->{message}{content};
        if (ref $c eq 'ARRAY' && grep { _type($_) eq 'tool_result' } @$c) {
            my @res = grep { _type($_) eq 'tool_result' } @$c;
            $last_error = $res[-1]{is_error} ? 1 : 0 unless defined $last_error;
            next;
        }
        last if _is_real_prompt($e);
    }
    return { last_error => $last_error ? 1 : 0 };
}

sub off_file { File::Spec->catfile($_[0] // '.', '.claude', 'homer-loop.off') }

sub disabled {
    my ($cwd) = @_;
    return 'HOMER_LOOP=off' if lc($ENV{HOMER_LOOP} // '') eq 'off';
    return 'project switch' if -e off_file($cwd);
    return '';
}

# Bounce counters live under the user's own config dir, not the shared temp
# dir: a predictable name in /tmp lets another local user pre-create or swap
# the file (symlink attack) or read how often sessions bounce.
sub bounce_file {
    (my $sid = shift // 'x') =~ s/[^\w-]//g;
    my $base = $ENV{CLAUDE_CONFIG_DIR} || File::Spec->catdir($ENV{HOME} || $ENV{USERPROFILE} || '.', '.claude');
    my $dir  = File::Spec->catdir($base, 'homer-loop');
    eval { File::Path::make_path($dir) };
    return File::Spec->catfile($dir, "bounces-$sid.count");
}

sub stats_file {
    my $base = $ENV{CLAUDE_CONFIG_DIR} || File::Spec->catdir($ENV{HOME} || $ENV{USERPROFILE} || '.', '.claude');
    return File::Spec->catfile($base, 'homer-loop', 'stats.json');
}

sub read_stats {
    my $f = stats_file();
    open my $fh, '<:raw', $f or return { checked => 0, caught => 0, kinds => {}, recent => [] };
    my $s = eval { JSON::PP->new->utf8->decode(do { local $/; <$fh> }) };
    close $fh;
    return $s || { checked => 0, caught => 0, kinds => {}, recent => [] };
}

# One entry per reply checked (not per bounce): totals, counts by kind, and the last 5 catches.
sub record_stats {
    my ($input, $hits) = @_;
    my $f = stats_file();
    eval {
        make_path(dirname($f));
        my $s = read_stats();
        $s->{checked}++;
        if (@$hits) {
            $s->{caught}++;
            my %k = map { (split /:/, $_)[0] => 1 } @$hits;
            $s->{kinds}{$_}++ for keys %k;
            unshift @{ $s->{recent} }, { at => time, cwd => $input->{cwd} // '', gaps => [ @$hits[ 0 .. ($#$hits < 2 ? $#$hits : 2) ] ] };
            splice @{ $s->{recent} }, 5 if @{ $s->{recent} } > 5;
        }
        open my $out, '>:raw', "$f.tmp" or die;
        print $out JSON::PP->new->utf8->canonical->pretty->encode($s);
        close $out;
        rename "$f.tmp", $f;
        1;
    };
}

1;
