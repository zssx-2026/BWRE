# hub/awk — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-awk-1.0.0.tar.gz | 10215 | 247E8ECC1D5B354FD6203EEEFA79BC0B |

构建命令：sh code/awk/build.sh
运行命令：code\awk\bwre.cmd
工具链：gawk 5.4.0 (Git for Windows) / gawk 5.3.2 (WSL Ubuntu 26.04)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/awk/。
