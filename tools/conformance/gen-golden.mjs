#!/usr/bin/env node
// Generate golden canonical outputs for every conformance case.
import fs from 'node:fs';
import path from 'node:path';
import { parseScene, parseEvents, canonical } from '../../spec/reference/engine.mjs';

const ROOT = path.resolve(import.meta.dirname, '..', '..');
const CASES = [
  ['editor', 'none'],
  ['editor', 'basic'],
  ['editor', 'dock'],
  ['maximized', 'menu'],
  ['maximized', 'none'],
  ['compact', 'none'],
  ['compact', 'activate'],
  ['nested', 'none'],
  ['nested', 'nested'],
];
const outDir = path.join(ROOT, 'spec', 'golden');
fs.mkdirSync(outDir, { recursive: true });
for (const [scene, events] of CASES) {
  const sc = parseScene(fs.readFileSync(path.join(ROOT, 'spec', 'scenes', scene + '.scene'), 'utf8'));
  const ev = events === 'none' ? [] : parseEvents(fs.readFileSync(path.join(ROOT, 'spec', 'events', events + '.events'), 'utf8'));
  const text = canonical(sc, ev, 'reference');
  const file = scene + '__' + events + '.golden';
  fs.writeFileSync(path.join(outDir, file), text);
  const lines = text.trim().split('\n');
  console.log(file.padEnd(30), lines.length + ' lines');
}
