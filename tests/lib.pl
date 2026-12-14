# Test helpers shared by the Perl test files.
use strict;
use warnings;
use JSON::PP ();
use File::Spec;
use File::Temp qw(tempdir);
use IPC::Open2;
our $JSON = JSON::PP->new->utf8->canonical;
our $TMP  = tempdir(CLEANUP => 1);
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
sub native_path {
    my ($p) = @_;
    return $p unless $^O eq "msys" || $^O eq "cygwin";
    chomp(my $w = `cygpath -w "$p"`);
    return $w;
}
1;
