# hub/tcl — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-tcl-1.0.0.tar.gz | 5862 | 5826D483F043DEA6C8F78554B225D927 |

构建命令：见 code/tcl/README.md
运行命令：node tools/wsl-wrap.mjs tclsh code/tcl/bin/bwre.tcl
工具链：tclsh 8.6 (WSL Ubuntu 26.04, distro zssx)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/tcl/。
