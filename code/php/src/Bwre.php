<?php

declare(strict_types=1);

namespace BWRE;

/**
 * BWRE/1 — Built-in Window Rendering Engine, PHP port.
 *
 * Library API (pure static functions, no I/O):
 *
 *   Engine::parseScene($text)          -> array scene
 *   Engine::parseEvents($text)         -> array of event arrays
 *   Engine::layout($scene, $ratios)    -> ['rects'=>[], 'splits'=>[], 'metrics'=>[]]
 *   Engine::hitTest($scene, $lay, $x, $y, $ctx) -> string token
 *   Engine::run($scene, $events)       -> ['lines'=>[], ...]
 *   Engine::canonical($scene, $events, $lang)   -> string
 *
 * Layout is integer-only: ratios are permille integers (0.72 -> 720) and a
 * child extent is floor((avail*permille + 500) / 1000). PHP's "/" yields a
 * float, so every division goes through self::idiv().
 */
final class Engine
{
    public const SPEC = 'BWRE/1';
    private const MIN_CHILD = 120;
    private const RESIZE = 6;
    /** ASCII whitespace only: identical tokenising in every port. */
    private const WS = " \t\r\n\f\v";

    public const DEFAULT_THEME = [
        'bg' => '#1b1b1b', 'chrome' => '#2b2b2b', 'border' => '#0e0e0e',
        'text' => '#d6d6d6', 'accent' => '#2d7ff9', 'panel' => '#232323',
        'panelHeader' => '#2f2f2f', 'tabActive' => '#3a3a3a', 'tabIdle' => '#262626',
        'btnHover' => '#3f3f3f', 'radius' => '8', 'titleH' => '40', 'tabH' => '32',
        'panelH' => '28', 'statusH' => '24', 'splitW' => '6', 'btnW' => '46',
    ];

    public static function clamp(int $v, int $lo, int $hi): int
    {
        // same evaluation order as the reference: lo wins when lo > hi
        return $v < $lo ? $lo : ($v > $hi ? $hi : $v);
    }

    /** Floor division on integers (PHP "/" is float, intdiv() truncates). */
    public static function idiv(int $a, int $b): int
    {
        if ($b === 0) {
            return 0;
        }
        $q = intdiv($a, $b);
        if (($a % $b) !== 0 && (($a < 0) !== ($b < 0))) {
            $q--;
        }
        return $q;
    }

    /** Truncate-towards-zero integer parse of a leading decimal. */
    public static function toInt($s): int
    {
        if ($s === null) {
            return 0;
        }
        $s = trim((string) $s, self::WS);
        $n = strlen($s);
        $i = 0;
        $sign = 1;
        if ($i < $n && ($s[$i] === '+' || $s[$i] === '-')) {
            if ($s[$i] === '-') {
                $sign = -1;
            }
            $i++;
        }
        $start = $i;
        while ($i < $n && $s[$i] >= '0' && $s[$i] <= '9') {
            $i++;
        }
        $digits = substr($s, $start, $i - $start);
        return $digits === '' ? 0 : $sign * (int) $digits;
    }

    /** Decimal string -> permille integer (0.72 -> 720) by digit slicing. */
    public static function permille($s): int
    {
        $s = trim((string) $s, self::WS);
        $neg = false;
        if ($s !== '' && $s[0] === '-') {
            $neg = true;
            $s = substr($s, 1);
        }
        $dot = strpos($s, '.');
        $ip = $dot === false ? $s : substr($s, 0, $dot);
        $fp = $dot === false ? '' : substr($s, $dot + 1);
        if ($ip === '') {
            $ip = '0';
        }
        $fp = substr($fp . '000', 0, 3);
        $v = self::toInt($ip) * 1000 + self::toInt($fp);
        return $neg ? -$v : $v;
    }

    /** Number of Unicode code points (tab width uses code points, not bytes). */
    public static function cpLen(string $s): int
    {
        if ($s === '') {
            return 0;
        }
        $n = preg_match_all('/./us', $s, $m);
        return $n === false ? strlen($s) : $n;
    }

    /** @return string[] */
    public static function tokenize(string $line): array
    {
        $out = [];
        $n = strlen($line);
        $i = 0;
        while ($i < $n) {
            while ($i < $n && strpos(self::WS, $line[$i]) !== false) {
                $i++;
            }
            if ($i >= $n) {
                break;
            }
            if ($line[$i] === '"') {
                $i++;
                $buf = '';
                while ($i < $n && $line[$i] !== '"') {
                    if ($line[$i] === '\\' && $i + 1 < $n) {
                        $i++;
                    }
                    $buf .= $line[$i];
                    $i++;
                }
                $i++;
                $out[] = $buf;
            } else {
                $start = $i;
                while ($i < $n && strpos(self::WS, $line[$i]) === false) {
                    $i++;
                }
                $out[] = substr($line, $start, $i - $start);
            }
        }
        return $out;
    }

    private static function at(array $t, int $i): string
    {
        return $i < count($t) ? (string) $t[$i] : '';
    }

    public static function parseScene(string $text): array
    {
        $sc = [
            'id' => 'scene', 'w' => 800, 'h' => 600, 'dpi' => 1, 'state' => 'normal',
            'active' => 1, 'title' => 'BWRE', 'theme' => self::DEFAULT_THEME, 'dock' => null,
            'tabs' => [], 'active_tab' => 0, 'menu' => ['open' => 0, 'items' => []], 'hits' => [],
        ];
        $dockRecords = [];
        foreach (preg_split('/\r?\n/', $text) as $raw) {
            $line = trim((string) $raw, self::WS);
            if ($line === '' || $line[0] === '#') {
                continue;
            }
            $t = self::tokenize($line);
            $k = $t[0];
            if ($k === 'scene') {
                $sc['id'] = self::at($t, 1);
                $sc['w'] = self::toInt(self::at($t, 2));
                $sc['h'] = self::toInt(self::at($t, 3));
                $sc['dpi'] = self::toInt(self::at($t, 4));
                $sc['state'] = self::at($t, 5);
                $sc['active'] = self::toInt(self::at($t, 6));
                $sc['title'] = count($t) > 7 ? $t[7] : 'BWRE';
            } elseif ($k === 'theme') {
                foreach (array_slice($t, 1) as $kv) {
                    $p = strpos($kv, '=');
                    if ($p !== false && $p > 0) {
                        $sc['theme'][substr($kv, 0, $p)] = substr($kv, $p + 1);
                    }
                }
            } elseif ($k === 'dock') {
                // PHP arrays are value types, so the dock lines are kept as preorder
                // records and the tree is linked after the loop (see below).
                $dockRecords[] = [
                    'depth' => self::toInt(self::at($t, 1)),
                    'node' => self::at($t, 2) === 'panel'
                        ? ['kind' => 'panel', 'name' => self::at($t, 3)]
                        : ['kind' => 'split', 'axis' => self::at($t, 2),
                            'ratio' => self::permille(self::at($t, 3)), 'children' => []],
                ];
            } elseif ($k === 'tabs') {
                $sc['tabs'] = array_slice($t, 2);
            } elseif ($k === 'active') {
                $sc['active_tab'] = self::toInt(self::at($t, 1));
            } elseif ($k === 'menu') {
                $sc['menu']['open'] = self::toInt(self::at($t, 1));
                $sc['menu']['items'] = array_slice($t, 3);
            } elseif ($k === 'hits') {
                $sc['hits'] = [];
            } elseif ($k === 'hit') {
                $sc['hits'][] = [self::toInt(self::at($t, 1)), self::toInt(self::at($t, 2))];
            }
        }

        if ($dockRecords !== []) {
            $kids = [];
            $byDepth = [];
            $root = null;
            foreach ($dockRecords as $idx => $rec) {
                $d = $rec['depth'];
                if ($d === 0) {
                    $root = $idx;
                } elseif (!isset($byDepth[$d - 1]) || $dockRecords[$byDepth[$d - 1]]['node']['kind'] !== 'split') {
                    throw new \RuntimeException('dock: bad parent depth ' . $d);
                } else {
                    $kids[$byDepth[$d - 1]][] = $idx;
                }
                $byDepth[$d] = $idx;
            }
            $build = static function (int $i) use (&$build, $dockRecords, $kids): array {
                $n = $dockRecords[$i]['node'];
                if ($n['kind'] === 'split') {
                    $n['children'] = array_map($build, $kids[$i] ?? []);
                }
                return $n;
            };
            $sc['dock'] = $root === null ? null : $build($root);
        }
        return $sc;
    }

    public static function parseEvents(string $text): array
    {
        $ev = [];
        foreach (preg_split('/\r?\n/', $text) as $raw) {
            $line = trim((string) $raw, self::WS);
            if ($line === '' || $line[0] === '#') {
                continue;
            }
            $t = self::tokenize($line);
            $ev[] = ['type' => $t[0], 'a' => self::at($t, 1), 'b' => self::at($t, 2),
                'c' => self::at($t, 3)];
        }
        return $ev;
    }

    public static function metrics(array $sc): array
    {
        $th = $sc['theme'];
        return [
            'titleH' => self::toInt($th['titleH']), 'tabH' => self::toInt($th['tabH']),
            'panelH' => self::toInt($th['panelH']), 'statusH' => self::toInt($th['statusH']),
            'splitW' => self::toInt($th['splitW']), 'btnW' => self::toInt($th['btnW']),
            'radius' => self::toInt($th['radius']),
        ];
    }

    public static function layout(array $sc, ?array $ratios = null): array
    {
        $w = $sc['w'];
        $h = $sc['h'];
        $m = self::metrics($sc);
        $rects = [];
        $splits = [];

        $push = static function (string $id, string $role, int $x, int $y, int $rw, int $rh) use (&$rects): void {
            $rects[] = ['id' => $id, 'role' => $role, 'x' => $x, 'y' => $y, 'w' => $rw, 'h' => $rh];
        };

        $push('frame', 'frame', 0, 0, $w, $h);
        $push('titlebar', 'titlebar', 0, 0, $w, $m['titleH']);
        $bw = $m['btnW'];
        $push('button.min', 'button', $w - 3 * $bw, 0, $bw, $m['titleH']);
        $push('button.max', 'button', $w - 2 * $bw, 0, $bw, $m['titleH']);
        $push('button.close', 'button', $w - $bw, 0, $bw, $m['titleH']);
        $push('tabstrip', 'tabstrip', 0, $m['titleH'], $w, $m['tabH']);

        $tx = 8;
        foreach ($sc['tabs'] as $i => $label) {
            $tw = self::clamp(60 + 7 * self::cpLen((string) $label), 120, 220);
            if ($tx + $tw > $w - 8) {
                $tw = max(0, $w - 8 - $tx);
            }
            $ty = $m['titleH'];
            $push('tab.' . $i, 'tab', $tx, $ty, $tw, $m['tabH']);
            $push('tabclose.' . $i, 'tabclose', $tx + $tw - 24,
                $ty + self::idiv($m['tabH'] - 16, 2), 16, 16);
            $tx += $tw + 2;
        }

        $push('statusbar', 'statusbar', 0, $h - $m['statusH'], $w, $m['statusH']);
        $dy = $m['titleH'] + $m['tabH'];
        $dh = $h - $dy - $m['statusH'];
        $push('docarea', 'docarea', 0, $dy, $w, $dh);

        $walk = null;
        $walk = static function (array $node, array $rect) use (&$walk, &$splits, $push, $m, $ratios): void {
            if ($node['kind'] === 'panel') {
                $push('panel.' . $node['name'], 'panel', $rect['x'], $rect['y'], $rect['w'], $rect['h']);
                $push('panelheader.' . $node['name'], 'panelheader', $rect['x'], $rect['y'],
                    $rect['w'], $m['panelH']);
                return;
            }
            $horiz = $node['axis'] === 'h';
            $avail = ($horiz ? $rect['w'] : $rect['h']) - $m['splitW'];
            $sid = (string) (count($splits) + 1);
            $ratio = ($ratios !== null && array_key_exists($sid, $ratios)) ? $ratios[$sid] : $node['ratio'];
            $a = self::idiv($avail * $ratio + 500, 1000);
            $lim = min(self::MIN_CHILD, $avail);
            $a = self::clamp($a, $lim, $avail - $lim);
            if ($horiz) {
                $arect = ['x' => $rect['x'], 'y' => $rect['y'], 'w' => $a, 'h' => $rect['h']];
                $srect = ['x' => $rect['x'] + $a, 'y' => $rect['y'], 'w' => $m['splitW'], 'h' => $rect['h']];
                $brect = ['x' => $rect['x'] + $a + $m['splitW'], 'y' => $rect['y'],
                    'w' => $avail - $a, 'h' => $rect['h']];
            } else {
                $arect = ['x' => $rect['x'], 'y' => $rect['y'], 'w' => $rect['w'], 'h' => $a];
                $srect = ['x' => $rect['x'], 'y' => $rect['y'] + $a, 'w' => $rect['w'], 'h' => $m['splitW']];
                $brect = ['x' => $rect['x'], 'y' => $rect['y'] + $a + $m['splitW'],
                    'w' => $rect['w'], 'h' => $avail - $a];
            }
            // register the split before descending so nested splitters get later ids
            $splits[] = ['id' => $sid, 'axis' => $node['axis'], 'ratio' => $ratio,
                'rect' => $rect, 'sRect' => $srect, 'avail' => $avail];
            $walk($node['children'][0], $arect);
            $push('splitter.' . $sid, 'splitter', $srect['x'], $srect['y'], $srect['w'], $srect['h']);
            $walk($node['children'][1], $brect);
        };

        if ($sc['dock'] !== null) {
            $walk($sc['dock'], ['x' => 0, 'y' => $dy, 'w' => $w, 'h' => $dh]);
        }

        if ($sc['menu']['open'] !== 0) {
            $mh = 32;
            $mw = 200;
            $push('menu', 'menu', 8, $m['titleH'], $mw, $mh * count($sc['menu']['items']));
            foreach (array_keys($sc['menu']['items']) as $i) {
                $push('menu.' . $i, 'menuitem', 8, $m['titleH'] + $i * $mh, $mw, $mh);
            }
        }

        return ['rects' => $rects, 'splits' => $splits, 'metrics' => $m];
    }

    public static function inside(array $r, int $x, int $y): bool
    {
        return $x >= $r['x'] && $y >= $r['y'] && $x < $r['x'] + $r['w'] && $y < $r['y'] + $r['h'];
    }

    public static function hitTest(array $sc, array $lay, int $x, int $y, ?array $ctx = null): string
    {
        $state = ($ctx !== null && !empty($ctx['state'])) ? $ctx['state'] : $sc['state'];
        $menuOpen = ($ctx !== null && array_key_exists('menu', $ctx)) ? $ctx['menu'] : $sc['menu']['open'];
        $byId = [];
        foreach ($lay['rects'] as $r) {
            $byId[$r['id']] = $r;
        }

        if ($menuOpen !== 0) {
            $menu = $byId['menu'] ?? null;
            if ($menu !== null && self::inside($menu, $x, $y)) {
                foreach (array_keys($sc['menu']['items']) as $i) {
                    $it = $byId['menu.' . $i] ?? null;
                    if ($it !== null && self::inside($it, $x, $y)) {
                        return 'menu.' . $i;
                    }
                }
                return 'menu';
            }
        }

        if ($state === 'normal' && $x >= 0 && $x < $sc['w'] && $y >= 0 && $y < $sc['h']) {
            $e = self::RESIZE;
            $l = $x < $e;
            $r = $x >= $sc['w'] - $e;
            $t = $y < $e;
            $b = $y >= $sc['h'] - $e;
            if ($t && $l) {
                return 'resize.nw';
            }
            if ($t && $r) {
                return 'resize.ne';
            }
            if ($b && $l) {
                return 'resize.sw';
            }
            if ($b && $r) {
                return 'resize.se';
            }
            if ($t) {
                return 'resize.n';
            }
            if ($b) {
                return 'resize.s';
            }
            if ($l) {
                return 'resize.w';
            }
            if ($r) {
                return 'resize.e';
            }
        }

        foreach (['button.close', 'button.max', 'button.min'] as $rid) {
            $r = $byId[$rid] ?? null;
            if ($r !== null && self::inside($r, $x, $y)) {
                return $rid;
            }
        }

        foreach (array_keys($sc['tabs']) as $i) {
            $c = $byId['tabclose.' . $i] ?? null;
            if ($c !== null && self::inside($c, $x, $y)) {
                return 'tabclose.' . $i;
            }
            $t = $byId['tab.' . $i] ?? null;
            if ($t !== null && self::inside($t, $x, $y)) {
                return 'tab.' . $i;
            }
        }

        foreach ($lay['splits'] as $s) {
            if (self::inside($s['sRect'], $x, $y)) {
                return 'splitter.' . $s['id'];
            }
        }

        foreach ($lay['rects'] as $r) {
            if ($r['role'] === 'panelheader' && self::inside($r, $x, $y)) {
                return 'panelheader.' . substr($r['id'], 12);
            }
        }

        $ts = $byId['tabstrip'] ?? null;
        if ($ts !== null && self::inside($ts, $x, $y)) {
            return 'tabstrip';
        }
        $tb = $byId['titlebar'] ?? null;
        if ($tb !== null && self::inside($tb, $x, $y)) {
            return 'caption';
        }
        $sb = $byId['statusbar'] ?? null;
        if ($sb !== null && self::inside($sb, $x, $y)) {
            return 'statusbar';
        }
        if ($x >= 0 && $y >= 0 && $x < $sc['w'] && $y < $sc['h']) {
            return 'client';
        }
        return 'outside';
    }

    public static function run(array $sc, array $events): array
    {
        $l0 = self::layout($sc);
        $hits = [];
        foreach ($sc['hits'] as $hit) {
            $hits[] = ['x' => $hit[0], 'y' => $hit[1],
                'token' => self::hitTest($sc, $l0, $hit[0], $hit[1],
                    ['state' => $sc['state'], 'menu' => $sc['menu']['open']])];
        }

        $st = ['active' => $sc['active'], 'state' => $sc['state'],
            'activeTab' => $sc['active_tab'], 'menu' => $sc['menu']['open']];
        $ratios = [];
        foreach ($l0['splits'] as $s) {
            $ratios[$s['id']] = $s['ratio'];
        }
        $ops = [];
        $drag = null;
        $hover = null;
        $w = $sc['w'];

        foreach ($events as $e) {
            $x = self::toInt($e['a']);
            $y = self::toInt($e['b']);
            if ($e['type'] === 'down') {
                $tok = self::hitTest($sc, self::layout($sc, $ratios), $x, $y,
                    ['state' => $st['state'], 'menu' => $st['menu']]);
                if ($st['active'] === 0) {
                    $st['active'] = 1;
                    $ops[] = 'activate';
                }
                if ($st['menu'] !== 0 && strncmp($tok, 'menu', 4) !== 0) {
                    $st['menu'] = 0;
                    $ops[] = 'menu.close';
                    $tok = self::hitTest($sc, self::layout($sc, $ratios), $x, $y,
                        ['state' => $st['state'], 'menu' => $st['menu']]);
                }
                if ($tok === 'caption' || $tok === 'tabstrip') {
                    $drag = ['mode' => 'move', 'lastX' => $x, 'lastY' => $y, 'snapped' => false];
                    $ops[] = 'drag.start move';
                } elseif (strncmp($tok, 'resize.', 7) === 0) {
                    $drag = ['mode' => 'resize', 'edge' => substr($tok, 7), 'lastX' => $x, 'lastY' => $y];
                    $ops[] = 'resize.start ' . $drag['edge'];
                } elseif ($tok === 'button.min') {
                    $st['state'] = 'minimized';
                    $ops[] = 'minimize';
                } elseif ($tok === 'button.max') {
                    if ($st['state'] === 'maximized') {
                        $st['state'] = 'normal';
                        $ops[] = 'restore';
                    } else {
                        $st['state'] = 'maximized';
                        $ops[] = 'maximize';
                    }
                } elseif ($tok === 'button.close') {
                    $ops[] = 'close';
                } elseif (strncmp($tok, 'tabclose.', 9) === 0) {
                    $i = self::toInt(substr($tok, 9));
                    $ops[] = 'close-tab ' . $i;
                    $tabs = $sc['tabs'];
                    array_splice($tabs, $i, 1);
                    $sc['tabs'] = $tabs;
                    $st['activeTab'] = self::clamp($st['activeTab'], 0, max(0, count($sc['tabs']) - 1));
                    if (count($sc['tabs']) === 0) {
                        $ops[] = 'close';
                    }
                } elseif (strncmp($tok, 'tab.', 4) === 0) {
                    $st['activeTab'] = self::toInt(substr($tok, 4));
                    $ops[] = 'activate-tab ' . $st['activeTab'];
                } elseif (strncmp($tok, 'splitter.', 9) === 0) {
                    $sid = substr($tok, 9);
                    $drag = ['mode' => 'splitter', 'sid' => $sid, 'lastX' => $x, 'lastY' => $y];
                    $ops[] = 'splitter.start ' . $sid;
                } elseif (strncmp($tok, 'panelheader.', 12) === 0) {
                    $ops[] = 'panel.drag ' . substr($tok, 12);
                } elseif (strncmp($tok, 'menu.', 5) === 0) {
                    $ops[] = 'menu.command ' . substr($tok, 5);
                    $st['menu'] = 0;
                }
            } elseif ($e['type'] === 'move') {
                if ($drag !== null && $drag['mode'] === 'move') {
                    $dx = $x - $drag['lastX'];
                    $dy = $y - $drag['lastY'];
                    $drag['lastX'] = $x;
                    $drag['lastY'] = $y;
                    $ops[] = 'window.move ' . $dx . ' ' . $dy;
                    // snap latch: the first qualifying edge fires once per drag
                    if (!$drag['snapped']) {
                        if ($y <= 6) {
                            $ops[] = 'snap.top';
                            $drag['snapped'] = true;
                        } elseif ($x <= 6) {
                            $ops[] = 'snap.left';
                            $drag['snapped'] = true;
                        } elseif ($x >= $w - 6) {
                            $ops[] = 'snap.right';
                            $drag['snapped'] = true;
                        }
                    }
                } elseif ($drag !== null && $drag['mode'] === 'resize') {
                    $dx = $x - $drag['lastX'];
                    $dy = $y - $drag['lastY'];
                    $drag['lastX'] = $x;
                    $drag['lastY'] = $y;
                    $ops[] = 'resize ' . $drag['edge'] . ' ' . $dx . ' ' . $dy;
                } elseif ($drag !== null && $drag['mode'] === 'splitter') {
                    $lc = self::layout($sc, $ratios);
                    $sp = null;
                    foreach ($lc['splits'] as $s) {
                        if ($s['id'] === $drag['sid']) {
                            $sp = $s;
                            break;
                        }
                    }
                    if ($sp !== null && $sp['avail'] > 0) {
                        $pos = $sp['axis'] === 'h' ? $x - $sp['rect']['x'] : $y - $sp['rect']['y'];
                        $ratio = self::clamp(self::idiv(1000 * $pos + self::idiv($sp['avail'], 2), $sp['avail']), 200, 800);
                        $ratios[$drag['sid']] = $ratio;
                        $ops[] = 'splitter ' . $drag['sid'] . ' ' . $ratio;
                    }
                } else {
                    $tok = self::hitTest($sc, self::layout($sc, $ratios), $x, $y,
                        ['state' => $st['state'], 'menu' => $st['menu']]);
                    if ($tok !== $hover) {
                        $hover = $tok;
                        $ops[] = 'hover ' . $tok;
                    }
                }
            } elseif ($e['type'] === 'up') {
                if ($drag !== null) {
                    $ops[] = ($drag['mode'] === 'move' ? 'drag' : $drag['mode']) . '.end';
                    $drag = null;
                }
            } elseif ($e['type'] === 'dbl') {
                $tok = self::hitTest($sc, self::layout($sc, $ratios), $x, $y,
                    ['state' => $st['state'], 'menu' => $st['menu']]);
                if ($tok === 'caption' || $tok === 'tabstrip') {
                    if ($st['state'] === 'maximized') {
                        $st['state'] = 'normal';
                        $ops[] = 'restore';
                    } else {
                        $st['state'] = 'maximized';
                        $ops[] = 'maximize';
                    }
                }
            } elseif ($e['type'] === 'key') {
                if ($e['a'] === 'Escape' && $st['menu'] !== 0) {
                    $st['menu'] = 0;
                    $ops[] = 'menu.close';
                } elseif ($e['a'] === 'F11') {
                    if ($st['state'] === 'maximized') {
                        $st['state'] = 'normal';
                        $ops[] = 'restore';
                    } else {
                        $st['state'] = 'maximized';
                        $ops[] = 'maximize';
                    }
                }
            }
        }

        $lay = self::layout($sc, $ratios);
        $lines = [];
        foreach ($lay['rects'] as $r) {
            $lines[] = implode(' ', ['L', $r['id'], $r['role'], $r['x'], $r['y'], $r['w'], $r['h']]);
        }
        foreach ($hits as $h) {
            $lines[] = implode(' ', ['H', $h['x'], $h['y'], $h['token']]);
        }
        foreach ($ops as $o) {
            $lines[] = 'O ' . $o;
        }
        $rat = [];
        foreach ($lay['splits'] as $s) {
            $rat[] = $s['id'] . ':' . $ratios[$s['id']];
        }
        $ratStr = $rat === [] ? '-' : implode(';', $rat);
        $lines[] = 'S active=' . ($st['active'] !== 0 ? 1 : 0) . ' state=' . $st['state']
            . ' tab=' . $st['activeTab'] . ' menu=' . $st['menu'] . ' ratios=' . $ratStr;
        return ['lines' => $lines, 'state' => $st, 'ratios' => $ratios, 'ops' => $ops,
            'hits' => $hits, 'layout' => $lay];
    }

    public static function canonical(array $sc, array $events, string $lang = 'php'): string
    {
        $res = self::run($sc, $events);
        return implode("\n", array_merge([self::SPEC . ' ' . $lang], $res['lines'], ['END'])) . "\n";
    }
}
