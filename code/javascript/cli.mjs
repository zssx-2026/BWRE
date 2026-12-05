#!/usr/bin/env node
// BWRE/1 JavaScript CLI -- thin wrapper over the library in src/engine.mjs.
import fs from 'node:fs';
import { parseScene, parseEvents, canonical } from './src/engine.mjs';

let scenePath = null, eventsPath = null, lang = 'javascript';
for (let i = 2; i < process.argv.length; i++) {
  if (process.argv[i] === '--scene') scenePath = process.argv[++i];
  else if (process.argv[i] === '--events') eventsPath = process.argv[++i];
  else if (process.argv[i] === '--lang') lang = process.argv[++i];
}
if (!scenePath) { console.error('usage: bwre --scene <file.scene> [--events <file.events>] [--lang <id>]'); process.exit(2); }
const sc = parseScene(fs.readFileSync(scenePath, 'utf8'));
const ev = eventsPath ? parseEvents(fs.readFileSync(eventsPath, 'utf8')) : [];
process.stdout.write(canonical(sc, ev, lang));