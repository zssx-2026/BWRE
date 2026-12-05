# hub/javascript — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-javascript-1.0.0.tar.gz | 5498 | 068A9D24D8614C6B7E8F65C49F61838B |

构建命令：见 code/javascript/README.md
运行命令：node code/javascript/cli.mjs
工具链：node 24 (Windows)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/javascript/。
