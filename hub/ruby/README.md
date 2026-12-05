# hub/ruby — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-ruby-1.0.0.tar.gz | 5060 | 054520E55F9CCFCC77A41EF17C3804F1 |

构建命令：wsl sh code/ruby/build.sh
运行命令：node tools/wsl-wrap.mjs ruby code/ruby/bin/bwre
工具链：ruby 3 (WSL Ubuntu 26.04, distro zssx)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/ruby/。
