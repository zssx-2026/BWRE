#!/usr/bin/env perl
# BWRE/1 thin CLI.  usage:
#   bwre.pl --scene <path.scene> [--events <path.events>] [--lang <id>]
#   bwre.pl --self-test
#
# Windows paths ("D:\dir\x.scene") are accepted and mapped to /mnt/d/dir/x.scene
# so one command line works from cmd.exe, PowerShell and inside WSL.

use strict;
use warnings;
use FindBin qw($Bin);
use lib "$Bin/../lib";
use BWRE;
use Encode ();

my $SELFTEST_SCENE = <<'SCENE';
scene selftest 640 420 1.0 normal 1 "BWRE - selftest"
theme titleH=32 tabH=28 panelH=24 statusH=20 splitW=4 btnW=38
dock 0 v 0.7
dock 1 panel canvas
dock 1 panel console
tabs 2 "a.bwre" "b.bwre"
active 0
menu 0 0
hits 3
hit 2 2
hit 320 16
hit 320 300
SCENE

my $SELFTEST_EVENTS = <<'EVENTS';
down 320 300
move 320 290
up 320 290
dbl 320 16
EVENTS

sub wsl_path {
    my ($p) = @_;
    return '' if !defined $p;
    if ( $p =~ /\A([A-Za-z]):[\\\/]/ ) {
        my $drive = lc $1;
        my $rest  = substr( $p, 2 );
        $rest =~ s/\\/\//g;
        return "/mnt/$drive$rest";
    }
    return $p;
}

sub read_text {
    my ($path) = @_;
    open my $fh, '<:encoding(UTF-8)', $path or die "cannot read $path: $!\n";
    local $/;
    my $text = <$fh>;
    close $fh;
    $text = '' if !defined $text;
    $text =~ s/\r\n/\n/g;
    return $text;
}

my $scene_path;
my $events_path;
my $lang = 'perl';
while ( my $a = shift @ARGV ) {
    if ( $a eq '--scene' ) {
        $scene_path = wsl_path( shift @ARGV );
    }
    elsif ( $a eq '--events' ) {
        $events_path = wsl_path( shift @ARGV );
    }
    elsif ( $a eq '--lang' ) {
        $lang = shift @ARGV // 'perl';
    }
    elsif ( $a eq '--self-test' ) {
        binmode STDOUT, ':raw';
        print Encode::encode( 'UTF-8',
            BWRE::canonical( BWRE::parse_scene($SELFTEST_SCENE),
                BWRE::parse_events($SELFTEST_EVENTS), $lang ) );
        exit 0;
    }
}

if ( !defined $scene_path || $scene_path eq '' ) {
    print STDERR "usage: bwre.pl --scene <path.scene> [--events <path.events>] "
        . "[--lang <id>] | --self-test\n";
    exit 2;
}

my $sc = BWRE::parse_scene( read_text($scene_path) );
my $ev = defined $events_path ? BWRE::parse_events( read_text($events_path) ) : [];
binmode STDOUT, ':raw';
print Encode::encode( 'UTF-8', BWRE::canonical( $sc, $ev, $lang ) );
exit 0;
