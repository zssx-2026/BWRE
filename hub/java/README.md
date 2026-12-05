# hub/java — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre.jar | 34064 | 7E7836B0CD8644D562E692EA6CD24909 |

构建命令：powershell -NoProfile -ExecutionPolicy Bypass -File code/java/build.ps1
运行命令：java -cp hub/java/bwre.jar bwre.Main
工具链：javac 25.0.3 (Windows), --release 17
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/java/。
