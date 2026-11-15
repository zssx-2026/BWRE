// BWRE/1 tokenizer and permille parsing.
// Scenes are line oriented: whitespace separated tokens, a double-quoted token may
// contain \" as a literal quote. Ratios are decimal strings converted to integer
// permille without any floating point (0.72 -> 720).

export function tokenize(line) {
  const out = [];
  let i = 0;
  const n = line.length;
  const isSpace = (c) => c === ' ' || c === '\t' || c === '\r' || c === '\n' || c === '\f' || c === '\v';
  while (i < n) {
    while (i < n && isSpace(line[i])) i++;
    if (i >= n) break;
    if (line[i] === '"') {
      i++;
      let s = '';
      while (i < n && line[i] !== '"') {
        if (line[i] === '\\' && i + 1 < n) i++;
        s += line[i++];
      }
      i++;
      out.push(s);
    } else {
      let s = '';
      while (i < n && !isSpace(line[i])) s += line[i++];
      out.push(s);
    }
  }
  return out;
}

export function permille(spec) {
  let s = String(spec).trim();
  let neg = false;
  if (s.startsWith('-')) { neg = true; s = s.slice(1); }
  const dot = s.indexOf('.');
  let ip = dot < 0 ? s : s.slice(0, dot);
  let fp = dot < 0 ? '' : s.slice(dot + 1);
  if (ip === '') ip = '0';
  fp = (fp + '000').slice(0, 3);
  const v = parseInt(ip, 10) * 1000 + parseInt(fp, 10);
  return neg ? -v : v;
}

export function toInt(v) {
  const n = parseInt(String(v), 10);
  return Number.isNaN(n) ? 0 : n;
}
