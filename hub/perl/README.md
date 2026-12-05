# hub/perl — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-perl-1.0.0.tar.gz | 6699 | 0D8AFCD886166A27ECC60E2D80E06920 |

构建命令：wsl sh code/perl/build.sh
运行命令：node tools/wsl-wrap.mjs perl code/perl/bin/bwre.pl
工具链：perl 5 (WSL Ubuntu 26.04, distro zssx)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/perl/。
