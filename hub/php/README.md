# hub/php — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-php-1.0.0.tar.gz | 7023 | FFDE083F8C1C5363C9EFBB75E6B476ED |

构建命令：wsl sh code/php/build.sh
运行命令：node tools/wsl-wrap.mjs php code/php/bin/bwre.php
工具链：php 8 (WSL Ubuntu 26.04, distro zssx)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/php/。
