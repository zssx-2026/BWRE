# BWRE/1 — awk 实现

纯 awk（POSIX awk 语法，无 gawk 扩展）实现的 BWRE/1 引擎：场景解析、整数布局、
命中测试、交互状态机与规范化输出。参考实现为 `spec/reference/engine.mjs`，
输出逐字节一致（首行语言标识除外）。

## 文件

    code/awk/
      src/bwre_core.awk     整数运算、permille 解析、分词器、行读取
      src/bwre_scene.awk    .scene / .events 解析器 + 停靠树（扁平数组）
      src/bwre_layout.awk   场景 -> 有序矩形列表 + splitter 记录
      src/bwre_hit.awk      点 -> token（规范第 5 节的优先级）
      src/bwre_engine.awk   事件状态机（down/move/up/dbl/key）+ 规范化输出
      src/bwre_cli.awk      薄 CLI（BEGIN 块，只做 argv -> 库函数）
      bwre.cmd              Windows 启动器（自动找 gawk/awk）
      bwre.sh               POSIX 启动器（Linux / WSL / Git Bash）
      test/crosscheck.sh    对 gawk / mawk / awk 逐一跑 9 个用例并 diff golden
      entry.json            注册项

awk 没有结构体，所以库内部用平行数组表示矩形（`RID/RROLE/RX/RY/RW/RH`）、
splitter（`SPLIT_*`）和停靠树（`DK_*`），函数即库 API：
`bwre_parse_scene` / `bwre_parse_events` / `bwre_layout` / `bwre_hit` /
`bwre_run` / `bwre_emit`。

## 构建

无编译步骤（解释执行）。打包分发包：

    sh code/awk/build.sh          # Linux / WSL / Git Bash
    pwsh code/awk/build.ps1       # Windows

产物：`hub/awk/bwre-awk-1.0.0.tar.gz`。

## 运行

    code\awk\bwre.cmd --scene spec\scenes\editor.scene --events spec\events\basic.events --lang awk
    sh code/awk/bwre.sh --scene spec/scenes/editor.scene --events spec/events/basic.events --lang awk

直接调用解释器（模块按此顺序拼接，`-f` 顺序只影响 BEGIN 块）：

    gawk -f src/bwre_core.awk -f src/bwre_scene.awk -f src/bwre_layout.awk \
         -f src/bwre_hit.awk -f src/bwre_engine.awk -f src/bwre_cli.awk \
         --scene scene.scene [--events events.events] [--lang awk]

mawk 会把 `--scene` 当成选项，需要在参数前加 `--` 终止选项解析。

## 已验证事实（实测）

- `node tools/conformance/run.mjs --lang awk` -> **9/9 PASS**（Windows，gawk 5.4.0，Git for Windows）。
- WSL Ubuntu 26.04 上 `sh code/awk/test/crosscheck.sh`：gawk 5.3.2 **9/9**、mawk 1.3.4 **9/9**。
- 输出为 LF，无 CRLF 转换（MSYS2 gawk 写管道为二进制模式，实测字节 `61 0a 62 0a`）。
- tab 宽度按 Unicode 码点计数：启动器设 `LC_ALL=C.UTF-8`，否则 gawk 在 C locale 下按字节计数
  （实测 `length("é")`：C.UTF-8 为 1，C 为 2）。mawk 恒按字节计数，因此非 ASCII 标签标题请用 gawk。

## 未验证

- 未在商业 UNIX awk（如 Solaris / AIX 自带 awk）上运行；代码只用 POSIX 特性，但没有实机证据。
- 未实现可选参数 `--svg` 与 `--self-test`（规范第 1 节标为 optional）。
