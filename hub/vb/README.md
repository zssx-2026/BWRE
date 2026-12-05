# hub/vb — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-vb-1.0.0.zip | 9597 | 6007308643915A2CF03D98FCAA6EB15E |

构建命令：powershell -NoProfile -ExecutionPolicy Bypass -File code\vb\build.ps1
运行命令：code\vb\bin\BwreCli.exe
工具链：.NET Framework 4.0 vbc.exe (VB 10)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/vb/。
