# hub/python — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre-python-1.0.0.tar.gz | 6305 | BE41F72B9D04D9E412B4F8E8EB5FAA62 |

构建命令：python code/python/build.py
运行命令：python code/python/cli.py
工具链：python 3.14.7 (Windows, tkinter 9.0)
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/python/。
