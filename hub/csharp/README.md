# hub/csharp — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-csharp-1.0.0.zip | 9357 | 9C6C02FFFA5D14A6FFA756C72F079BB4 |

构建命令：powershell -NoProfile -ExecutionPolicy Bypass -File code\csharp\build.ps1
运行命令：code\csharp\bin\BwreCli.exe
工具链：.NET Framework 4.0 csc.exe (C# 5)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/csharp/。
