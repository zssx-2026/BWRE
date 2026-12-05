# Fortran — BWRE/1

BWRE/1（自渲染窗口引擎）的 Fortran 2008 实现。**库模块 + 薄 CLI**，不是单个 main。

## 文件

| 文件 | 作用 |
| --- | --- |
| `bwre_engine.f90` | `module bwre_engine`：场景/事件解析、布局、命中测试、交互状态机、规范化输出 |
| `bwre_cli.f90` | `program bwre_cli`：解析 `--scene/--events/--lang`，调用库并逐行输出 |
| `build.sh` / `build.ps1` | 一条命令构建 `bwre.exe` |

## 构建与运行

```sh
./build.sh                                        # Linux / WSL gfortran
pwsh -File ./build.ps1                            # Windows MinGW gfortran
./bwre.exe --scene spec/scenes/editor.scene --events spec/events/basic.events --lang fortran
```

Windows 构建额外传 `-Wl,--stack,33554432`：引擎把矩形表与规范化输出缓冲放在栈上。

## 库 API

```fortran
use bwre_engine
type(scene_t) :: sc
type(ev_t) :: ev(384)
integer :: nev, nlines
character(len=MAXLINE) :: lines(MAXLINES)

call load_scene('spec/scenes/editor.scene', sc)
call load_events('spec/events/basic.events', ev, nev)
call run_engine(sc, ev, nev, 'fortran', lines, nlines)   ! lines(1:nlines) 即规范化文本
```

另有 `layout_of(sc, L, ratios, use_ratios)` 单独算布局、`hit_test(sc, L, x, y, state, menu)`
单独命中测试、`canonical(...)` 直接拿整段文本。`permille()` 按十进制字符串解析比例
（`0.72` → `720`），全程无浮点。

## 实现要点

- **整数布局**：`a = floor((avail*permille + 500)/1000)`，`floordiv` 保证负数也按 floor
  取整；`a` 再夹到 `[min(120,avail), avail-min(120,avail)]`。
- **发射顺序**（规范第 4 节）：frame → titlebar → 三个按钮 → tabstrip → 每 tab 紧跟 tabclose
  → statusbar → docarea → dock 递归（叶子 panel + panelheader；分裂先左后 splitter 再右）
  → menu 覆盖层。splitter 编号按发射顺序，与树深无关。
- **命中优先级**（规范第 5 节）：menu 覆盖层 → resize 边框（仅 normal 态）→ 窗口按钮 →
  tabclose/tab → splitter → panelheader → tabstrip → caption → statusbar → client → outside。
- **状态机**：`down/move/up/dbl/key` 五类事件；拖拽期 snap 每个 drag 只锁一次；splitter
  拖拽把位置换算成 permille 并夹到 `[200,800]`；无拖拽的 move 只在 token 变化时发 hover。
- **上限**：`MAXRECT=192`、`MAXOP=384`、`MAXLINES=768` 等为编译期常量，超限直接报错退出
  而不是静默截断。

## 验证

```
node tools/conformance/run.mjs --lang fortran
```

结果：**9/9 PASS**（tier = full）。

## 未验证项

- 只在 Windows gfortran 16.1 上编译运行过；Linux/WSL 的 gfortran 未实测（`build.sh` 未跑）。
- 未做多线程/可重入验证：大数组被 gfortran 移到静态存储，单线程 CLI 无影响。
