# BWRE/1 — Rust 移植

BWRE/1 自绘窗口引擎的 Rust 实现，crate `bwre`：库 + 薄 bin，纯 `std`，无第三方依赖。

## 结构

| 文件 | 作用 |
| --- | --- |
| `src/lib.rs` | 库：`parse_scene` / `parse_events` / `layout` / `hit_test` / `run` / `canonical`，以及 `Rect` `Split` `Metrics` `DockNode` `Scene` `Event` `Layout` `RunResult` 类型 |
| `src/main.rs` | 薄 bin：解析 `--scene` `--events` `--lang`，打印规范输出 |
| `Cargo.toml` | package `bwre` 1.0.0，edition 2021，`[lib]` + `[[bin]]` |

## 构建与运行

```sh
# cargo 不在 PATH：C:\Users\REDMI\.cargo\bin\cargo.exe
"C:\Users\REDMI\.cargo\bin\cargo.exe" build --release --manifest-path code/rust/Cargo.toml
"C:\Users\REDMI\.cargo\bin\cargo.exe" run --quiet --manifest-path code/rust/Cargo.toml -- --scene spec/scenes/editor.scene --events spec/events/basic.events --lang rust
```

## 已验证

在 `D:\dev\Codehub\BWRE` 下执行 `node tools/conformance/run.mjs --lang rust`：

```text
rust          full    9/9       PASS
1/1 languages fully conformant
```

构建：release 15.6s、debug 5.8s，均 rc=0（单编译器串行执行）。

## 实现要点

- 布局全整数：比例千分比整数，`a = (avail*ratio + 500)/1000` 后夹到 `[min(120,avail), avail-min(120,avail)]`。
- `floor_div` 手写向下取整（Rust `/` 向零截断），负数坐标与规范 `Math.floor` 一致。
- dock 树用 arena：`Scene::dock_nodes: Vec<DockNode>` + `dock: Option<usize>`，子节点存索引，避免自引用。
- 输出逐字节固定：LF、单空格、末行 `END`，首行 `BWRE/1 <lang>`。
