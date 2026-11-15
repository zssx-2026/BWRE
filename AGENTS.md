# BWRE — agent working agreement

BWRE (Built-in Window Rendering Engine) is an Adobe-style **self-rendered window** engine:
the app paints its own title bar, document tabs, docked panels, splitters and status bar,
hit-tests every pixel itself and implements move / 8-way resize / minimize / maximize / close.
It is specified once (spec/SPEC.md, version BWRE/1) and implemented in 48 languages.

## Non-negotiable facts

1. **spec/SPEC.md is normative.** The reference implementation is spec/reference/engine.mjs.
   Golden outputs are spec/golden/*.golden. If a port disagrees with the golden file, the port is wrong.
2. **Integer math only.** Ratios are permille integers (0.72 -> 720). Split sizes use
   a = floor((avail*permille + 500)/1000). No floats in layout, no locale-dependent formatting.
3. **Byte-exact output.** One space between fields, LF endings, END as the last line,
   first line BWRE/1 <your-id> (the only line conformance ignores).
4. **Never edit shared files**: spec/**, tools/**, manifest.json, README.md, AGENTS.md,
   hub/<other-language>/, code/<other-language>/. Your write scope is code/<your-langs>/ and
   hub/<your-langs>/ only. Do not run git commands; the Lead commits and pushes.
5. **No secrets in output.** Never print tokens or environment variables.

## Deliverable per language

    code/<id>/
      <source files>            engine + CLI (library API preferred over a monolith)
      README.md                how to build/run, what the artifact is, what is verified
      entry.json               registry entry, see below
      build.(ps1|sh)           optional but preferred: one command to build the library
    hub/<id>/
      <library artifact>       compiled lib/jar/dll/wheel/npm tarball/rlib/... or packaged source
      README.md                artifact name, exact build command, size, sha256, how to use

`entry.json` (write it, the runner picks it up automatically):

    {
      "id": "python",
      "dir": "code/python",
      "tier": "full",
      "status": "verified",
      "toolchain": "python 3.12",
      "run": "python code/python/bwre.py",
      "build": "optional shell command that builds hub/python",
      "native": false,
      "notes": "one line"
    }

`tier` is `full` (L+H+O+S) or `layout` (L+H only, for languages with no practical event loop).
Use `layout` only when genuinely justified and say why in notes.

## Verification (must pass before you report done)

    node tools/conformance/run.mjs --lang <id>

Expect `9/9 PASS`. Do not report success without pasting that line. If your language needs a
build step first, run it, then the conformance command.

## Toolchain reality on this machine

- Windows: node 24, python 3.14, java 25 + javac, go 1.27, rustc/cargo 1.99 (%USERPROFILE%\\.cargo\\bin,
  not on PATH), MSVC 2022 BuildTools (vswhere), MinGW g++/gcc 16.1, gfortran 16.1, csc.exe and
  vbc.exe from .NET Framework 4.0.30319, PowerShell 7, git.
- WSL Ubuntu 26.04 (bare): apt installs are allowed and network works. Install what you need,
  but keep it small and serial. Marker file /tmp/bwre-toolchain.done means the shared install
  pass finished; extra tools go to /opt/bwre-tools.
- **RAM is tight (often <1 GB free).** Never run several compilers at once, prefer small builds,
  use /tmp for WSL work, and avoid heavyweight IDEs/servers.

## Style

- A library API (parse scene -> layout -> hit-test -> run events) plus a thin CLI, not one giant main.
- Comment the non-obvious parts (permille, hit priority, snap latch). No dead code, no TODOs
  pretending to be features.
- README in Chinese with an English code-block section is fine; keep it short and factual.

## Report back

Reply with: language id, files written (paths), build command used, the exact conformance line,
hub artifact path + size, and anything not verified. No marketing prose.
