# hub/rust — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre.exe | 232448 | 442E381A0A2A5B46CBEF7D8596D7B9E9 |
| libbwre.rlib | 258830 | A88E53FB237EF93BBEB1027D0DEE88B2 |

构建命令："C:\Users\REDMI\.cargo\bin\cargo.exe" build --release --manifest-path code/rust/Cargo.toml
运行命令："C:\Users\REDMI\.cargo\bin\cargo.exe" run --quiet --manifest-path code/rust/Cargo.toml --
工具链：cargo/rustc 1.99 (C:\Users\REDMI\.cargo\bin)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/rust/。
