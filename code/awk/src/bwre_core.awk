# BWRE/1 — core helpers: integer math, permille, tokenizer, line IO.
# Ratios are integer permille (720 == 0.72) so layout never touches floating point.
# This file is part of the awk port of the reference engine (spec/reference/engine.mjs).

function bwre_clamp(v, lo, hi) {
  return v < lo ? lo : (v > hi ? hi : v)
}

# floor(n / d) for any sign of n; int() truncates toward zero, Math.floor does not.
function bwre_floor_div(n, d,   q) {
  q = int(n / d)
  if (q * d > n) q--
  return q
}

# Decimal string -> permille: "0.72" -> 720, "1" -> 1000, "-0.5" -> -500.
# Digits are parsed by hand so no libc strtod rounding can ever leak into layout.
function bwre_permille(s,   neg, dot, ip, fp, v) {
  s = s ""
  neg = 0
  if (substr(s, 1, 1) == "-") { neg = 1; s = substr(s, 2) }
  dot = index(s, ".")
  if (dot == 0) { ip = s; fp = "" } else { ip = substr(s, 1, dot - 1); fp = substr(s, dot + 1) }
  if (ip == "") ip = "0"
  fp = substr(fp "000", 1, 3)
  v = bwre_digits(ip) * 1000 + bwre_digits(fp)
  return neg ? -v : v
}

# Value of the leading decimal digits of s (stops at the first non-digit).
function bwre_digits(s,   i, n, c, d, v) {
  n = length(s)
  v = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    d = index("0123456789", c)
    if (d == 0) break
    v = v * 10 + (d - 1)
  }
  return v
}

function bwre_is_space(c) {
  return c == " " || c == "\t" || c == "\r" || c == "\n" || c == "\f" || c == "\v"
}

# Tokenize one line into TOK[1..TOK_N]; a double-quoted token may contain \" escapes.
# Mirrors tokenize() in the reference engine exactly (same quoting rules).
function bwre_tokenize(line,   n, i, c, s, len) {
  TOK_N = 0
  len = length(line)
  i = 1
  while (i <= len) {
    while (i <= len && bwre_is_space(substr(line, i, 1))) i++
    if (i > len) break
    if (substr(line, i, 1) == "\"") {
      i++
      s = ""
      while (i <= len && substr(line, i, 1) != "\"") {
        if (substr(line, i, 1) == "\\" && i + 1 <= len) i++
        s = s substr(line, i, 1)
        i++
      }
      i++
      TOK[++TOK_N] = s
    } else {
      s = ""
      while (i <= len && !bwre_is_space(substr(line, i, 1))) { s = s substr(line, i, 1); i++ }
      TOK[++TOK_N] = s
    }
  }
  return TOK_N
}

# Read a text file into LINE_BUF[1..N_LINE]; returns the line count, -1 when unreadable.
# Trailing CR is stripped so a CRLF scene parses exactly like a LF one.
function bwre_read_lines(path,   line, n, st) {
  n = 0
  if (path == "") return -1
  st = (getline line < path)
  while (st > 0) {
    sub(/\r$/, "", line)
    LINE_BUF[++n] = line
    st = (getline line < path)
  }
  close(path)
  N_LINE = n
  return st < 0 ? -1 : n
}

# Leading / trailing blank stripping; the scene grammar trims every line.
function bwre_trim(s) {
  sub(/^[ \t\r\f\v]+/, "", s)
  sub(/[ \t\r\f\v]+$/, "", s)
  return s
}
# Spec constants (SPEC.md 4). Kept in a BEGIN block because awk has no top-level
# constant statements outside a rule.
BEGIN {
  MIN_CHILD = 120
  RESIZE_PX = 6
}
