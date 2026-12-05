# hub/fortran — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre_cli.f90 | 972 | 8002B0090D6A1A5FED801AAADA05F5A2 |
| bwre_engine.f90 | 32200 | 4248591F6A0464DF8CD5EA76D17A75BD |
| bwre_engine.mod | 4286 | 0810A12C6BF9A1BF919130879276418B |
| libbwre.a | 687344 | 6106F05730DF84270F0616EB0E5DCBFE |

构建命令：wsl -d zssx -u root bash /mnt/d/dev/Codehub/BWRE/code/fortran/build.sh
运行命令：node tools/wsl-wrap.mjs bwre_fortran
工具链：gfortran 15.2 (WSL Ubuntu 26.04, distro zssx)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/fortran/。
