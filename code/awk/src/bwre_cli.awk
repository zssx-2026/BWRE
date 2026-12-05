# BWRE/1 — thin awk CLI.
#   awk -f bwre_core.awk ... -f bwre_cli.awk --scene <path.scene> [--events <path.events>] [--lang <id>]
# The library entry points are bwre_parse_scene / bwre_parse_events / bwre_layout /
# bwre_hit / bwre_run / bwre_emit; this file only wires argv to them.

BEGIN {
  cli_scene = ""
  cli_events = ""
  cli_lang = "awk"

  for (cli_i = 1; cli_i < ARGC; cli_i++) {
    if (ARGV[cli_i] == "--scene") cli_scene = ARGV[++cli_i]
    else if (ARGV[cli_i] == "--events") cli_events = ARGV[++cli_i]
    else if (ARGV[cli_i] == "--lang") cli_lang = ARGV[++cli_i]
  }

  if (cli_scene == "") {
    printf "usage: awk -f src/*.awk --scene <path.scene> [--events <path.events>] [--lang <id>]\n" > "/dev/stderr"
    exit 2
  }
  if (!bwre_parse_scene(cli_scene)) {
    printf "bwre-awk: %s\n", ERR > "/dev/stderr"
    exit 1
  }
  if (cli_events != "") {
    if (!bwre_parse_events(cli_events)) {
      printf "bwre-awk: %s\n", ERR > "/dev/stderr"
      exit 1
    }
  }
  bwre_run()
  bwre_emit(cli_lang)
  exit 0
}
