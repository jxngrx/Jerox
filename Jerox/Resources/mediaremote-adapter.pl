#!/usr/bin/perl
use strict;
use warnings;
use Cwd qw(abs_path);
use DynaLoader ();

# Usage:
#   /usr/bin/perl mediaremote-adapter.pl /path/to/MediaRemoteAdapter.framework <get|stream|test|send ID|seek SECONDS>
#
# Apple's /usr/bin/perl is a platform binary (com.apple.perl, no library validation),
# allowing this helper framework to query MediaRemote.framework on macOS 15.4+ and macOS 26 (Tahoe).

my ($framework_path, $command, $arg) = @ARGV;

if (!defined $framework_path || !defined $command) {
    print STDERR "Usage: $0 <MediaRemoteAdapter.framework> <get|stream|test|send ID|seek SECONDS>\n";
    exit 64;
}

my $resolved_framework = abs_path($framework_path) || $framework_path;
my $binary_path = $resolved_framework;
if (-d $resolved_framework) {
    $binary_path = "$resolved_framework/MediaRemoteAdapter";
}

if (!-e $binary_path) {
    print STDERR "MediaRemoteAdapter binary not found at: $binary_path\n";
    exit 66;
}

$ENV{MR_ADAPTER_CMD} = $command;
$ENV{MR_ADAPTER_ARG} = defined $arg ? $arg : "";
$ENV{MR_ADAPTER_PARENT_PID} = getppid();

my $handle = DynaLoader::dl_load_file($binary_path, 0)
    or die "Failed to load $binary_path: " . DynaLoader::dl_error() . "\n";

my $symbol = DynaLoader::dl_find_symbol($handle, "xs_mr_adapter_run")
    || DynaLoader::dl_find_symbol($handle, "_xs_mr_adapter_run")
    or die "Failed to locate xs_mr_adapter_run: " . DynaLoader::dl_error() . "\n";

DynaLoader::dl_install_xsub("main::mr_adapter_run", $symbol);
mr_adapter_run();
exit 0;
