# hub/cpp — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre.hpp | 3098 | FD7F7BDC208982CC2BD6D42C66524800 |
| libbwre.a | 132934 | BF5D94837FE2F532BA00E8BB5723E63B |

构建命令：powershell -NoProfile -ExecutionPolicy Bypass -File code/cpp/build.ps1
运行命令：code\cpp\bwre.exe
工具链：g++ 16.1.0 (MinGW-w64 UCRT, -std=c++17)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/cpp/。
