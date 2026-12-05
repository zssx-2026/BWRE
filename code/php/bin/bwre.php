#!/usr/bin/env php
<?php

declare(strict_types=1);

/**
 * BWRE/1 thin CLI.  usage:
 *   bwre --scene <path.scene> [--events <path.events>] [--lang <id>]
 *   bwre --self-test
 *
 * Windows paths ("D:\dir\x.scene") are accepted and mapped to /mnt/d/dir/x.scene
 * so one command line works from cmd.exe, PowerShell and inside WSL.
 */

use BWRE\Engine;

require __DIR__ . '/../src/Bwre.php';

const SELFTEST_SCENE = <<<'SCENE'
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
SCENE;

const SELFTEST_EVENTS = <<<'EVENTS'
down 320 300
move 320 290
up 320 290
dbl 320 16
EVENTS;

function wslPath(string $path): string
{
    if (preg_match('#^([A-Za-z]):[\\\\/]#', $path, $m) === 1) {
        return '/mnt/' . strtolower($m[1]) . strtr(substr($path, 2), '\\', '/');
    }
    return $path;
}

function readText(string $path): string
{
    $text = file_get_contents($path);
    if ($text === false) {
        fwrite(STDERR, 'cannot read ' . $path . "\n");
        exit(1);
    }
    return str_replace("\r\n", "\n", $text);
}

$scenePath = null;
$eventsPath = null;
$lang = 'php';
$argvList = array_slice($argv, 1);
for ($i = 0; $i < count($argvList); $i++) {
    $a = $argvList[$i];
    if ($a === '--scene') {
        $scenePath = wslPath($argvList[++$i] ?? '');
    } elseif ($a === '--events') {
        $eventsPath = wslPath($argvList[++$i] ?? '');
    } elseif ($a === '--lang') {
        $lang = $argvList[++$i] ?? 'php';
    } elseif ($a === '--self-test') {
        fwrite(STDOUT, Engine::canonical(Engine::parseScene(SELFTEST_SCENE),
            Engine::parseEvents(SELFTEST_EVENTS), $lang));
        exit(0);
    }
}

if ($scenePath === null || $scenePath === '') {
    fwrite(STDERR, "usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>] | --self-test\n");
    exit(2);
}

$sc = Engine::parseScene(readText($scenePath));
$ev = $eventsPath !== null ? Engine::parseEvents(readText($eventsPath)) : [];
fwrite(STDOUT, Engine::canonical($sc, $ev, $lang));
exit(0);
