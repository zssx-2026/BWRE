# BWRE/1 — Go 移植

BWRE/1 自绘窗口引擎的 Go 实现：场景解析 → 整数布局 → 命中测试 → 交互状态机 → 规范化输出。

## 结构

| 文件 | 作用 |
| --- | --- |
| `engine.go` | 库 `package bwre`：`ParseScene` / `ParseEvents` / `LayoutScene` / `HitTest` / `Run` / `Canonical`，以及 `Rect` `Split` `Metrics` `Scene` `Event` 等类型 |
| `cmd/bwre/main.go` | 薄 CLI：解析 `--scene` `--events` `--lang`，打印规范输出 |
| `go.mod` | module `bwre`，go 1.21 |

## 构建与运行

```sh
# 在仓库根目录 D:\dev\Codehub\BWRE 下
go -C code/go build -o ../../hub/go/bwre.exe ./cmd/bwre
go -C code/go run ./cmd/bwre -- --scene spec/scenes/editor.scene --events spec/events/basic.events --lang go
```

只依赖标准库，无第三方模块。

## 已验证

在 `D:\dev\Codehub\BWRE` 下执行 `node tools/conformance/run.mjs --lang go`：

```text
go            full    9/9       PASS
1/1 languages fully conformant
```

构建产物：`hub/go/bwre.exe`，2,786,816 字节。

## 实现要点

- 全部布局用 `int` 运算：比例以千分比整数存储（0.72 → 720），分割点 `a = (avail*ratio + 500) / 1000` 后夹到 `[min(120,avail), avail-min(120,avail)]`。
- `floorDiv` 显式处理负数向下取整（Go 的 `/` 向零截断），与规范 oracle 的 `Math.floor` 一致。
- 标题宽度按 Unicode 字符数计（`utf8.RuneCountInString`），与 JS `String.length` 的差异只在非 ASCII 标题出现时才有影响，规范用例全为 ASCII。
- 输出逐字节固定：LF 换行、单空格分隔、末行 `END`，首行 `BWRE/1 go`。
