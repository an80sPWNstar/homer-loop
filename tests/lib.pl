# Test helpers shared by the Perl test files.
use strict;
use warnings;
use JSON::PP ();
use File::Spec;
use File::Temp qw(tempdir);
use IPC::Open2;
our $JSON = JSON::PP->new->utf8->canonical;
# A native Windows path when one is available: the Node edition's scripts are
# native node.exe and cannot read /tmp-style MSYS paths. Cygwin perl (Git for
# Windows) rewrites TEMP/TMP to /tmp, so ask cygpath for the real Windows temp
# dir; cygpath may not be on PATH, so also try the Git for Windows location.
my $win_temp = '';
if ($^O eq 'msys' || $^O eq 'cygwin') {
    for my $cp ('cygpath', '/c/Program Files/Git/usr/bin/cygpath.exe', 'C:/Program Files/Git/usr/bin/cygpath.exe') {
        chomp(my $w = `"$cp" -w /tmp 2>/dev/null`);
        if ($w =~ /^[A-Za-z]:[\/\\]/) { $win_temp = $w; last }
    }
}
our $WIN_TEMP = $win_temp;
our $TMP = tempdir(CLEANUP => 1, DIR => ($win_temp ne '' ? $win_temp : undef));
my $n = 0;
sub slurp_json { open my $f, '<:raw', $_[0] or die "$_[0]: $!"; local $/; my $s = $JSON->decode(<$f>); close $f; $s }
sub transcript {
    my $f = File::Spec->catfile($TMP, 't' . ++$n . '.jsonl');
    open my $fh, '>:raw', $f or die $!;
    print $fh $JSON->encode($_), "\n" for @_;
    close $fh;
    return $f;
}
sub user_msg { { type => 'user', message => { role => 'user', content => $_[0] } } }
sub say_msg  { { type => 'assistant', message => { role => 'assistant', content => [ { type => 'text', text => $_[0] } ] } } }
sub tool_msg { { type => 'assistant', message => { role => 'assistant', content => [ { type => 'tool_use', id => 't1', name => 'Bash', input => {} } ] } } }
sub result_msg { { type => 'user', message => { role => 'user', content => [ { type => 'tool_result', tool_use_id => 't1', content => 'x', is_error => ($_[0] ? JSON::PP::true : JSON::PP::false) } ] } } }
# Run a hook script (argv list) with a JSON input; returns decoded JSON output or undef.
sub run_hook {
    my ($argv, $input, %env) = @_;
    local @ENV{ keys %env } = values %env;
    my $pid = open2(my $out, my $in, @$argv);
    binmode $in; binmode $out;
    print $in $JSON->encode($input);
    close $in;
    local $/;
    my $o = <$out> // '';
    waitpid $pid, 0;
    return $o eq '' ? undef : $JSON->decode($o);
}
sub run_cmd {
    my ($argv, $cwd, %env) = @_;
    local @ENV{ keys %env } = values %env;
    require Cwd; my $old = Cwd::getcwd(); chdir $cwd or die;
    my $pid = open2(my $out, my $in, @$argv); close $in;
    local $/; my $o = <$out> // ''; waitpid $pid, 0; chdir $old;
    return $o;
}
# Git Bash perl uses /tmp-style paths; a native Windows node needs C:\ paths.
# Without cygpath on PATH, convert /tmp/... by hand: cygwin maps /tmp to the
# Windows temp dir, whose native form we computed above ($WIN_TEMP).
sub native_path {
    my ($p) = @_;
    return $p unless $^O eq "msys" || $^O eq "cygwin";
    return $p if $p =~ m{^[A-Za-z]:[\/\\]};    # already a Windows path
    chomp(my $w = `cygpath -w "$p" 2>/dev/null`);
    return $w if $w =~ /\S/;
    if ($p =~ m{^/tmp(/|$)} && $WIN_TEMP ne '') {
        (my $rest = $p) =~ s{^/tmp}{};
        $rest =~ s{/}{\\}g;
        return $WIN_TEMP . $rest;
    }
    return $p;
}
1;
