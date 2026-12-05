# BWRE — Built-in Window Rendering Engine

用 **48 种编程语言** 各写一遍的 Adobe 风格「内置窗口渲染」引擎：没有系统标题栏，标题栏 / 文档标签 /
停靠面板 / 分隔条 / 状态栏全部由应用自己绘制，并自己命中测试、自己实现拖动、八向缩放、最小化、最大化、关闭。

同一份规范（`spec/SPEC.md`，版本 **BWRE/1**）定义布局、命中测试与交互状态机；每个语言实现都必须在
`spec/golden/` 的 9 个用例上**逐字节**输出一致的结果。

![editor](docs/screenshots/editor.svg)

## 仓库结构

```
spec/                 BWRE/1 规范、参考实现（node）、场景与事件夹具、golden 输出
code/<language>/      每种语言的实现：库 API + 薄 CLI + README + entry.json（+ 可选原生窗口 demo）
hub/<language>/       每种语言的库产物：静态库/动态库/jar/dll/wheel/npm 包/gem/... + 构建说明
tools/conformance/    golden 生成器、一致性运行器、manifest 合并器
tools/render/         把规范输出渲染成 SVG（用于文档与截图）
tools/install/        工具链安装脚本（WSL）
manifest.json         语言注册表（由各语言 entry.json 合并而来）
```

## 快速开始

```bash
# 1. 看一个语言是否符合规范
node tools/conformance/run.mjs --lang python

# 2. 跑全部语言（矩阵）
node tools/conformance/run.mjs

# 3. 用参考实现渲染某个场景
node spec/reference/engine.mjs --scene spec/scenes/editor.scene --events spec/events/basic.events
node tools/render/svg.mjs --scene spec/scenes/editor.scene --out docs/screenshots/editor.svg
```

## 一致性矩阵

| language | tier | cases | status |
|---|---|---|---|
| awk | full | 9/9 | PASS |
| c | full | 9/9 | PASS |
| cpp | full | 9/9 | PASS |
| csharp | full | 9/9 | PASS |
| dart | full | 0/9 | FAIL |
| fortran | full | 9/9 | PASS |
| go | full | 9/9 | PASS |
| java | full | 9/9 | PASS |
| perl | full | 0/9 | FAIL |
| php | full | 0/9 | FAIL |
| python | full | 9/9 | PASS |
| reference | full | 9/9 | PASS |
| ruby | full | 0/9 | FAIL |
| rust | full | 9/9 | PASS |
| vb | full | 9/9 | PASS |
| zig | full | 0/9 | FAIL |

合计：11/16 个语言全部用例通过（9 个用例）。

## 规范要点（为什么这样设计）

- **整数千分比**：所有分割比例存成 permille 整数（0.72 → 720），分割尺寸 `a = floor((avail*permille+500)/1000)`，
  任何语言（包括 COBOL、汇编、Verilog）都能用整数运算复现同一位图布局，不存在浮点误差。
- **矩形发射顺序固定**：frame → titlebar → 三个窗口按钮 → tabstrip → 每个 tab 与其关闭按钮 → statusbar →
  docarea → 停靠树中序（分隔条夹在两个孩子之间）→ 菜单覆盖层。输出顺序就是绘制顺序。
- **命中优先级固定**：菜单 → 6px 缩放边框 → 窗口按钮 → 标签关闭/标签 → 分隔条 → 面板头 → 标签栏空白 →
  标题栏 → 状态栏 → 客户区 → 外部。缩放边框压过所有子控件，这正是 Adobe 的手感来源。
- **事件 → 操作**：down/move/up/dbl/key 五类事件驱动一个显式状态机，输出 `activate`、`window.move`、
  `snap.top`、`resize <edge>`、`splitter <k> <permille>` 等可审计操作序列。
- **两档 tier**：`full` 输出布局+命中+操作+状态；`layout` 只输出布局+命中（给没有实际事件循环的语言）。

## 语言清单（48）

Python · Java · JavaScript · TypeScript · C · C++ · C# · Go · Rust · Swift · Kotlin · Ruby · PHP · Scala · R ·
MATLAB · Perl · Lua · Dart · Objective-C · SQL · Shell/Bash · PowerShell · Haskell · Elixir · Erlang · Clojure ·
F# · Visual Basic · Assembly · COBOL · Fortran · Julia · Groovy · Solidity · Zig · Nim · OCaml · Lisp · Prolog ·
Delphi/Object Pascal · Ada · AWK · SAS · Scratch · VHDL · Verilog · Tcl

## 许可

MIT。参考实现与全部移植代码为本仓库原创；交互常量参照 Adobe Photoshop / After Effects 的公开交互行为，
未包含任何 Adobe 代码或资源。
