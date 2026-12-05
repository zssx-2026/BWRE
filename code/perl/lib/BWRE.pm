package BWRE;

# BWRE/1 - Built-in Window Rendering Engine, Perl port.
#
# Library API (pure functions, no I/O):
#
#   parse_scene($text)            -> scene hashref
#   parse_events($text)           -> arrayref of event hashrefs
#   layout($scene, \%ratios)      -> { rects => [...], splits => [...] }
#   hit_test($scene, $lay, $x, $y, \%ctx) -> token string
#   run_engine($scene, $events)   -> { lines => [...], ... }
#   canonical($scene, $events, $lang) -> string
#
# Layout is integer-only: ratios are permille integers (0.72 -> 720) and a
# child extent is floor((avail*permille + 500) / 1000). idiv() does the floor
# with C-integer division, so no float ever reaches the layout.

use strict;
use warnings;
use Encode ();

our $VERSION = '1.00';
our $SPEC    = 'BWRE/1';

my $MIN_CHILD = 120;
my $RESIZE    = 6;
# Perl has no \v string escape (it passes a literal "v" through), so the
# ASCII whitespace set is spelled with explicit hex escapes.
my $WS        = " \t\r\n\x0c\x0b";

my %DEFAULT_THEME = (
    bg => '#1b1b1b', chrome => '#2b2b2b', border => '#0e0e0e',
    text => '#d6d6d6', accent => '#2d7ff9', panel => '#232323',
    panelHeader => '#2f2f2f', tabActive => '#3a3a3a', tabIdle => '#262626',
    btnHover => '#3f3f3f', radius => '8', titleH => '40', tabH => '32',
    panelH => '28', statusH => '24', splitW => '6', btnW => '46',
);

sub clamp {
    my ( $v, $lo, $hi ) = @_;
    # same evaluation order as the reference: lo wins when lo > hi
    return $lo if $v < $lo;
    return $hi if $v > $hi;
    return $v;
}

# Floor division on integers (Perl's / is float, int() truncates towards zero).
sub idiv {
    my ( $a, $b ) = @_;
    return 0 if $b == 0;
    my $q;
    { use integer; $q = $a / $b; }
    $q-- if ( $q * $b != $a ) && ( ( $a < 0 ) != ( $b < 0 ) );
    return $q;
}

sub ws_strip {
    my ($s) = @_;
    $s =~ s/\A[ \t\r\n\x0c\x0b]+//;
    $s =~ s/[ \t\r\n\x0c\x0b]+\z//;
    return $s;
}

# Truncate-towards-zero integer parse of a leading decimal.
sub to_int {
    my ($s) = @_;
    return 0 if !defined $s;
    $s = ws_strip("$s");
    my $n     = length $s;
    my $i     = 0;
    my $sign  = 1;
    my $c     = substr( $s, 0, 1 );
    if ( $c eq '+' || $c eq '-' ) {
        $sign = -1 if $c eq '-';
        $i++;
    }
    my $start = $i;
    while ( $i < $n ) {
        $c = substr( $s, $i, 1 );
        last if $c lt '0' || $c gt '9';
        $i++;
    }
    my $digits = substr( $s, $start, $i - $start );
    return 0 if $digits eq '';
    return $sign * ( $digits + 0 );
}

# Decimal string -> permille integer (0.72 -> 720) by digit slicing.
sub permille {
    my ($s) = @_;
    $s = ws_strip("$s");
    my $neg = 0;
    if ( substr( $s, 0, 1 ) eq '-' ) {
        $neg = 1;
        $s = substr( $s, 1 );
    }
    my $dot = index( $s, '.' );
    my $ip  = $dot < 0 ? $s : substr( $s, 0, $dot );
    my $fp  = $dot < 0 ? '' : substr( $s, $dot + 1 );
    $ip = '0' if $ip eq '';
    $fp = substr( $fp . '000', 0, 3 );
    my $v = to_int($ip) * 1000 + to_int($fp);
    return $neg ? -$v : $v;
}

sub tokenize {
    my ($line) = @_;
    my @out;
    my $n = length $line;
    my $i = 0;
    while ( $i < $n ) {
        $i++ while $i < $n && index( $WS, substr( $line, $i, 1 ) ) >= 0;
        last if $i >= $n;
        if ( substr( $line, $i, 1 ) eq '"' ) {
            $i++;
            my $buf = '';
            while ( $i < $n && substr( $line, $i, 1 ) ne '"' ) {
                $i++ if substr( $line, $i, 1 ) eq '\\' && $i + 1 < $n;
                $buf .= substr( $line, $i, 1 );
                $i++;
            }
            $i++;
            push @out, $buf;
        }
        else {
            my $start = $i;
            $i++ while $i < $n && index( $WS, substr( $line, $i, 1 ) ) < 0;
            push @out, substr( $line, $start, $i - $start );
        }
    }
    return @out;
}

sub at {
    my ( $t, $i ) = @_;
    return $i < scalar(@$t) ? $t->[$i] : '';
}

sub parse_scene {
    my ($text) = @_;
    my $sc = {
        id => 'scene', w => 800, h => 600, dpi => 1, state => 'normal',
        active => 1, title => 'BWRE', theme => { %DEFAULT_THEME },
        dock => undef, tabs => [], active_tab => 0,
        menu => { open => 0, items => [] }, hits => [],
    };
    my @stack;
    for my $raw ( split /\r?\n/, $text ) {
        my $line = ws_strip($raw);
        next if $line eq '' || substr( $line, 0, 1 ) eq '#';
        my @t = tokenize($line);
        my $k = $t[0];
        if ( $k eq 'scene' ) {
            $sc->{id}     = at( \@t, 1 );
            $sc->{w}      = to_int( at( \@t, 2 ) );
            $sc->{h}      = to_int( at( \@t, 3 ) );
            $sc->{dpi}    = to_int( at( \@t, 4 ) );
            $sc->{state}  = at( \@t, 5 );
            $sc->{active} = to_int( at( \@t, 6 ) );
            $sc->{title}  = @t > 7 ? $t[7] : 'BWRE';
        }
        elsif ( $k eq 'theme' ) {
            for my $kv ( @t[ 1 .. $#t ] ) {
                my $p = index( $kv, '=' );
                $sc->{theme}{ substr( $kv, 0, $p ) } = substr( $kv, $p + 1 )
                    if $p > 0;
            }
        }
        elsif ( $k eq 'dock' ) {
            my $depth = to_int( at( \@t, 1 ) );
            my $node =
                at( \@t, 2 ) eq 'panel'
                ? { kind => 'panel', name => at( \@t, 3 ) }
                : { kind => 'split', axis => at( \@t, 2 ),
                    ratio => permille( at( \@t, 3 ) ), children => [] };
            pop @stack while @stack > $depth;
            if ( $depth == 0 ) {
                $sc->{dock} = $node;
            }
            else {
                my $parent = $depth - 1 < @stack ? $stack[ $depth - 1 ] : undef;
                die "dock: bad parent depth $depth\n"
                    if !$parent || $parent->{kind} ne 'split';
                push @{ $parent->{children} }, $node;
            }
            push @stack, undef while @stack < $depth;
            $stack[$depth] = $node;
        }
        elsif ( $k eq 'tabs' ) {
            $sc->{tabs} = [ @t[ 2 .. $#t ] ];
        }
        elsif ( $k eq 'active' ) {
            $sc->{active_tab} = to_int( at( \@t, 1 ) );
        }
        elsif ( $k eq 'menu' ) {
            $sc->{menu}{open}  = to_int( at( \@t, 1 ) );
            $sc->{menu}{items} = [ @t[ 3 .. $#t ] ];
        }
        elsif ( $k eq 'hits' ) {
            $sc->{hits} = [];
        }
        elsif ( $k eq 'hit' ) {
            push @{ $sc->{hits} },
                [ to_int( at( \@t, 1 ) ), to_int( at( \@t, 2 ) ) ];
        }
    }
    return $sc;
}

sub parse_events {
    my ($text) = @_;
    my @ev;
    for my $raw ( split /\r?\n/, $text ) {
        my $line = ws_strip($raw);
        next if $line eq '' || substr( $line, 0, 1 ) eq '#';
        my @t = tokenize($line);
        push @ev, { type => $t[0], a => at( \@t, 1 ), b => at( \@t, 2 ), c => at( \@t, 3 ) };
    }
    return \@ev;
}

sub metrics {
    my ($sc) = @_;
    my $th = $sc->{theme};
    return {
        titleH  => to_int( $th->{titleH} ),
        tabH    => to_int( $th->{tabH} ),
        panelH  => to_int( $th->{panelH} ),
        statusH => to_int( $th->{statusH} ),
        splitW  => to_int( $th->{splitW} ),
        btnW    => to_int( $th->{btnW} ),
        radius  => to_int( $th->{radius} ),
    };
}

sub layout {
    my ( $sc, $ratios ) = @_;
    my $w = $sc->{w};
    my $h = $sc->{h};
    my $m = metrics($sc);
    my @rects;
    my @splits;

    my $push = sub {
        my ( $id, $role, $x, $y, $rw, $rh ) = @_;
        push @rects,
            { id => $id, role => $role, x => $x, y => $y, w => $rw, h => $rh };
    };

    $push->( 'frame', 'frame', 0, 0, $w, $h );
    $push->( 'titlebar', 'titlebar', 0, 0, $w, $m->{titleH} );
    my $bw = $m->{btnW};
    $push->( 'button.min',   'button', $w - 3 * $bw, 0, $bw, $m->{titleH} );
    $push->( 'button.max',   'button', $w - 2 * $bw, 0, $bw, $m->{titleH} );
    $push->( 'button.close', 'button', $w - $bw,     0, $bw, $m->{titleH} );
    $push->( 'tabstrip', 'tabstrip', 0, $m->{titleH}, $w, $m->{tabH} );

    my $tx = 8;
    my $i  = 0;
    for my $label ( @{ $sc->{tabs} } ) {
        my $tw = clamp( 60 + 7 * length($label), 120, 220 );
        $tw = ( $w - 8 - $tx ) > 0 ? $w - 8 - $tx : 0 if $tx + $tw > $w - 8;
        my $ty = $m->{titleH};
        $push->( "tab.$i", 'tab', $tx, $ty, $tw, $m->{tabH} );
        $push->( "tabclose.$i", 'tabclose', $tx + $tw - 24,
            $ty + idiv( $m->{tabH} - 16, 2 ), 16, 16 );
        $tx += $tw + 2;
        $i++;
    }

    $push->( 'statusbar', 'statusbar', 0, $h - $m->{statusH}, $w, $m->{statusH} );
    my $dy = $m->{titleH} + $m->{tabH};
    my $dh = $h - $dy - $m->{statusH};
    $push->( 'docarea', 'docarea', 0, $dy, $w, $dh );

    my $walk;
    $walk = sub {
        my ( $node, $rect ) = @_;
        if ( $node->{kind} eq 'panel' ) {
            $push->( 'panel.' . $node->{name}, 'panel',
                $rect->{x}, $rect->{y}, $rect->{w}, $rect->{h} );
            $push->( 'panelheader.' . $node->{name}, 'panelheader',
                $rect->{x}, $rect->{y}, $rect->{w}, $m->{panelH} );
            return;
        }
        my $horiz = $node->{axis} eq 'h';
        my $avail = ( $horiz ? $rect->{w} : $rect->{h} ) - $m->{splitW};
        my $sid   = scalar(@splits) + 1;
        my $ratio = ( $ratios && exists $ratios->{$sid} ) ? $ratios->{$sid} : $node->{ratio};
        my $a = idiv( $avail * $ratio + 500, 1000 );
        my $lim = $MIN_CHILD < $avail ? $MIN_CHILD : $avail;
        $a = clamp( $a, $lim, $avail - $lim );
        my ( $arect, $srect, $brect );
        if ($horiz) {
            $arect = { x => $rect->{x}, y => $rect->{y}, w => $a, h => $rect->{h} };
            $srect = { x => $rect->{x} + $a, y => $rect->{y}, w => $m->{splitW}, h => $rect->{h} };
            $brect = { x => $rect->{x} + $a + $m->{splitW}, y => $rect->{y},
                w => $avail - $a, h => $rect->{h} };
        }
        else {
            $arect = { x => $rect->{x}, y => $rect->{y}, w => $rect->{w}, h => $a };
            $srect = { x => $rect->{x}, y => $rect->{y} + $a, w => $rect->{w}, h => $m->{splitW} };
            $brect = { x => $rect->{x}, y => $rect->{y} + $a + $m->{splitW},
                w => $rect->{w}, h => $avail - $a };
        }
        # register the split before descending so nested splitters get later ids
        push @splits,
            { id => "$sid", axis => $node->{axis}, ratio => $ratio,
              rect => $rect, sRect => $srect, avail => $avail };
        $walk->( $node->{children}[0], $arect );
        $push->( "splitter.$sid", 'splitter',
            $srect->{x}, $srect->{y}, $srect->{w}, $srect->{h} );
        $walk->( $node->{children}[1], $brect );
    };

    $walk->( $sc->{dock}, { x => 0, y => $dy, w => $w, h => $dh } ) if $sc->{dock};

    if ( $sc->{menu}{open} ) {
        my $mh = 32;
        my $mw = 200;
        my $n  = scalar @{ $sc->{menu}{items} };
        $push->( 'menu', 'menu', 8, $m->{titleH}, $mw, $mh * $n );
        for my $j ( 0 .. $n - 1 ) {
            $push->( "menu.$j", 'menuitem', 8, $m->{titleH} + $j * $mh, $mw, $mh );
        }
    }

    return { rects => \@rects, splits => \@splits, metrics => $m };
}

sub inside {
    my ( $r, $x, $y ) = @_;
    return $x >= $r->{x} && $y >= $r->{y} && $x < $r->{x} + $r->{w} && $y < $r->{y} + $r->{h};
}

sub hit_test {
    my ( $sc, $lay, $x, $y, $ctx ) = @_;
    my $state = ( $ctx && $ctx->{state} ) ? $ctx->{state} : $sc->{state};
    my $menu_open = ( $ctx && defined $ctx->{menu} ) ? $ctx->{menu} : $sc->{menu}{open};
    my %by_id = map { $_->{id} => $_ } @{ $lay->{rects} };

    if ($menu_open) {
        my $menu = $by_id{menu};
        if ( $menu && inside( $menu, $x, $y ) ) {
            my $n = scalar @{ $sc->{menu}{items} };
            for my $j ( 0 .. $n - 1 ) {
                my $it = $by_id{ "menu.$j" };
                return "menu.$j" if $it && inside( $it, $x, $y );
            }
            return 'menu';
        }
    }

    if ( $state eq 'normal' && $x >= 0 && $x < $sc->{w} && $y >= 0 && $y < $sc->{h} ) {
        my $e = $RESIZE;
        my $l = $x < $e;
        my $r = $x >= $sc->{w} - $e;
        my $t = $y < $e;
        my $b = $y >= $sc->{h} - $e;
        return 'resize.nw' if $t && $l;
        return 'resize.ne' if $t && $r;
        return 'resize.sw' if $b && $l;
        return 'resize.se' if $b && $r;
        return 'resize.n'  if $t;
        return 'resize.s'  if $b;
        return 'resize.w'  if $l;
        return 'resize.e'  if $r;
    }

    for my $rid (qw(button.close button.max button.min)) {
        my $r = $by_id{$rid};
        return $rid if $r && inside( $r, $x, $y );
    }

    my $ntabs = scalar @{ $sc->{tabs} };
    for my $j ( 0 .. $ntabs - 1 ) {
        my $c = $by_id{ "tabclose.$j" };
        return "tabclose.$j" if $c && inside( $c, $x, $y );
        my $t = $by_id{ "tab.$j" };
        return "tab.$j" if $t && inside( $t, $x, $y );
    }

    for my $s ( @{ $lay->{splits} } ) {
        return 'splitter.' . $s->{id} if inside( $s->{sRect}, $x, $y );
    }

    for my $r ( @{ $lay->{rects} } ) {
        return 'panelheader.' . substr( $r->{id}, 12 )
            if $r->{role} eq 'panelheader' && inside( $r, $x, $y );
    }

    my $ts = $by_id{tabstrip};
    return 'tabstrip' if $ts && inside( $ts, $x, $y );
    my $tb = $by_id{titlebar};
    return 'caption' if $tb && inside( $tb, $x, $y );
    my $sb = $by_id{statusbar};
    return 'statusbar' if $sb && inside( $sb, $x, $y );
    return 'client' if $x >= 0 && $y >= 0 && $x < $sc->{w} && $y < $sc->{h};
    return 'outside';
}

sub run_engine {
    my ( $sc, $events ) = @_;
    my $l0 = layout($sc);
    my @hits;
    for my $hh ( @{ $sc->{hits} } ) {
        push @hits,
            { x => $hh->[0], y => $hh->[1],
              token => hit_test( $sc, $l0, $hh->[0], $hh->[1],
                { state => $sc->{state}, menu => $sc->{menu}{open} } ) };
    }

    my $st = { active => $sc->{active}, state => $sc->{state},
        activeTab => $sc->{active_tab}, menu => $sc->{menu}{open} };
    my %ratios = map { $_->{id} => $_->{ratio} } @{ $l0->{splits} };
    my @ops;
    my $drag;
    my $hover;
    my $w = $sc->{w};

    for my $e (@$events) {
        my $x   = to_int( $e->{a} );
        my $y   = to_int( $e->{b} );
        my $typ = $e->{type};
        if ( $typ eq 'down' ) {
            my $tok = hit_test( $sc, layout( $sc, \%ratios ), $x, $y,
                { state => $st->{state}, menu => $st->{menu} } );
            if ( !$st->{active} ) {
                $st->{active} = 1;
                push @ops, 'activate';
            }
            if ( $st->{menu} && $tok !~ /\Amenu/ ) {
                $st->{menu} = 0;
                push @ops, 'menu.close';
                $tok = hit_test( $sc, layout( $sc, \%ratios ), $x, $y,
                    { state => $st->{state}, menu => $st->{menu} } );
            }
            if ( $tok eq 'caption' || $tok eq 'tabstrip' ) {
                $drag = { mode => 'move', lastX => $x, lastY => $y, snapped => 0 };
                push @ops, 'drag.start move';
            }
            elsif ( $tok =~ /\Aresize\.(.*)\z/s ) {
                $drag = { mode => 'resize', edge => $1, lastX => $x, lastY => $y };
                push @ops, 'resize.start ' . $drag->{edge};
            }
            elsif ( $tok eq 'button.min' ) {
                $st->{state} = 'minimized';
                push @ops, 'minimize';
            }
            elsif ( $tok eq 'button.max' ) {
                if ( $st->{state} eq 'maximized' ) {
                    $st->{state} = 'normal';
                    push @ops, 'restore';
                }
                else {
                    $st->{state} = 'maximized';
                    push @ops, 'maximize';
                }
            }
            elsif ( $tok eq 'button.close' ) {
                push @ops, 'close';
            }
            elsif ( $tok =~ /\Atabclose\.(\d+)\z/ ) {
                my $j = $1 + 0;
                push @ops, "close-tab $j";
                my @tabs = @{ $sc->{tabs} };
                splice @tabs, $j, 1;
                $sc = { %$sc, tabs => \@tabs };
                my $hi = scalar( @{ $sc->{tabs} } ) - 1;
                $hi = 0 if $hi < 0;
                $st->{activeTab} = clamp( $st->{activeTab}, 0, $hi );
                push @ops, 'close' if !@{ $sc->{tabs} };
            }
            elsif ( $tok =~ /\Atab\.(\d+)\z/ ) {
                $st->{activeTab} = $1 + 0;
                push @ops, 'activate-tab ' . $st->{activeTab};
            }
            elsif ( $tok =~ /\Asplitter\.(\d+)\z/ ) {
                my $sid = $1;
                $drag = { mode => 'splitter', sid => $sid, lastX => $x, lastY => $y };
                push @ops, "splitter.start $sid";
            }
            elsif ( $tok =~ /\Apanelheader\.(.*)\z/s ) {
                push @ops, 'panel.drag ' . $1;
            }
            elsif ( $tok =~ /\Amenu\.(\d+)\z/ ) {
                push @ops, 'menu.command ' . $1;
                $st->{menu} = 0;
            }
        }
        elsif ( $typ eq 'move' ) {
            if ( $drag && $drag->{mode} eq 'move' ) {
                my $dx = $x - $drag->{lastX};
                my $dy = $y - $drag->{lastY};
                $drag->{lastX} = $x;
                $drag->{lastY} = $y;
                push @ops, "window.move $dx $dy";
                # snap latch: the first qualifying edge fires once per drag
                if ( !$drag->{snapped} ) {
                    if ( $y <= 6 ) {
                        push @ops, 'snap.top';
                        $drag->{snapped} = 1;
                    }
                    elsif ( $x <= 6 ) {
                        push @ops, 'snap.left';
                        $drag->{snapped} = 1;
                    }
                    elsif ( $x >= $w - 6 ) {
                        push @ops, 'snap.right';
                        $drag->{snapped} = 1;
                    }
                }
            }
            elsif ( $drag && $drag->{mode} eq 'resize' ) {
                my $dx = $x - $drag->{lastX};
                my $dy = $y - $drag->{lastY};
                $drag->{lastX} = $x;
                $drag->{lastY} = $y;
                push @ops, 'resize ' . $drag->{edge} . " $dx $dy";
            }
            elsif ( $drag && $drag->{mode} eq 'splitter' ) {
                my $lc = layout( $sc, \%ratios );
                my ($sp) = grep { $_->{id} eq $drag->{sid} } @{ $lc->{splits} };
                if ( $sp && $sp->{avail} > 0 ) {
                    my $pos = $sp->{axis} eq 'h'
                        ? $x - $sp->{rect}{x}
                        : $y - $sp->{rect}{y};
                    my $ratio = clamp(
                        idiv( 1000 * $pos + idiv( $sp->{avail}, 2 ), $sp->{avail} ),
                        200, 800 );
                    $ratios{ $drag->{sid} } = $ratio;
                    push @ops, 'splitter ' . $drag->{sid} . " $ratio";
                }
            }
            else {
                my $tok = hit_test( $sc, layout( $sc, \%ratios ), $x, $y,
                    { state => $st->{state}, menu => $st->{menu} } );
                if ( !defined $hover || $tok ne $hover ) {
                    $hover = $tok;
                    push @ops, "hover $tok";
                }
            }
        }
        elsif ( $typ eq 'up' ) {
            if ($drag) {
                push @ops,
                    ( $drag->{mode} eq 'move' ? 'drag' : $drag->{mode} ) . '.end';
                $drag = undef;
            }
        }
        elsif ( $typ eq 'dbl' ) {
            my $tok = hit_test( $sc, layout( $sc, \%ratios ), $x, $y,
                { state => $st->{state}, menu => $st->{menu} } );
            if ( $tok eq 'caption' || $tok eq 'tabstrip' ) {
                if ( $st->{state} eq 'maximized' ) {
                    $st->{state} = 'normal';
                    push @ops, 'restore';
                }
                else {
                    $st->{state} = 'maximized';
                    push @ops, 'maximize';
                }
            }
        }
        elsif ( $typ eq 'key' ) {
            if ( $e->{a} eq 'Escape' && $st->{menu} ) {
                $st->{menu} = 0;
                push @ops, 'menu.close';
            }
            elsif ( $e->{a} eq 'F11' ) {
                if ( $st->{state} eq 'maximized' ) {
                    $st->{state} = 'normal';
                    push @ops, 'restore';
                }
                else {
                    $st->{state} = 'maximized';
                    push @ops, 'maximize';
                }
            }
        }
    }

    my $lay = layout( $sc, \%ratios );
    my @lines;
    for my $r ( @{ $lay->{rects} } ) {
        push @lines,
            join( ' ', 'L', $r->{id}, $r->{role}, $r->{x}, $r->{y}, $r->{w}, $r->{h} );
    }
    for my $hh (@hits) {
        push @lines, join( ' ', 'H', $hh->{x}, $hh->{y}, $hh->{token} );
    }
    push @lines, "O $_" for @ops;
    my $rat = join ';', map { $_->{id} . ':' . $ratios{ $_->{id} } } @{ $lay->{splits} };
    $rat = '-' if $rat eq '';
    push @lines,
        'S active=' . ( $st->{active} ? 1 : 0 ) . ' state=' . $st->{state}
        . ' tab=' . $st->{activeTab} . ' menu=' . $st->{menu} . ' ratios=' . $rat;

    return { lines => \@lines, state => $st, ratios => \%ratios, ops => \@ops,
        hits => \@hits, layout => $lay };
}

sub canonical {
    my ( $sc, $events, $lang ) = @_;
    $lang = 'perl' if !defined $lang;
    my $res = run_engine( $sc, $events );
    my @all = ( $SPEC . ' ' . $lang, @{ $res->{lines} }, 'END' );
    return join( "\n", @all ) . "\n";
}

1;
