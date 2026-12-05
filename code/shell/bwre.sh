// BWRE/1 shell (POSIX sh) port: the engine is a single POSIX sh script.
// Integer-only layout: a split child gets floor((avail*permille+500)/1000).
# The BWRE/1 engine lives in this directory as library files so that the CLI
# stays thin. All arithmetic is POSIX integer arithmetic -- no floats.
set -u

# --- permille: decimal string -> integer permille, no floating point ---
bwre_permille() {
  local s="$1" neg=0 ip fp v
  case "$s" in -*) neg=1; s="${s#-}" ;; esac
  case "$s" in *.*) ip="${s%%.*}"; fp="${s#*.}" ;; *) ip="$s"; fp="" ;; esac
  [ -n "$ip" ] || ip=0
  fp="$(printf '%s000' "$fp" | cut -c1-3)"
  v=$((10#$ip * 1000 + 10#$fp))
  [ "$neg" -eq 1 ] && v=$((-v))
  printf '%s\n' "$v"
}

bwre_to_int() { printf '%s\n' "$((10#$1))"; }

# --- tokenizer: whitespace separated, double-quoted token may contain \" ---
# Implemented with awk to keep quoting sane inside sh.
bwre_tokenize() {
  printf '%s\n' "$1" | awk '{
    n=split($0, t, /"/); out="";
    for(i=1;i<=n;i+=2){
      seg=t[i];
      gsub(/^[ \t]+|[ \t]+$/, "", seg);
      if(seg!="") out=out sep seg; sep="\n";
    }
    if(n>1 && t[n]!=""){ gsub(/^[ \t]+|[ \t]+$/,"",t[n]); if(t[n]!="") print t[n] }
    else print out
  }'
}

# The full scene parser, layout and hit-test are implemented in engine.sh,
# which this file sources. See engine.sh for the port of spec section 4-6.
. "$(dirname "$0")/engine.sh"