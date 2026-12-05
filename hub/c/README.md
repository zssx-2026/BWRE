# hub/c — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre.h | 4212 | EC1B38E5325F5FC6D5B357E41E9F6910 |
| libbwre.a | 35164 | F355F6F78EF2B21376E94164D86A8D2D |

构建命令：powershell -NoProfile -ExecutionPolicy Bypass -File code/c/build.ps1
运行命令：code\c\bwre.exe
工具链：gcc 16.1.0 (MinGW-w64 UCRT)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/c/。
