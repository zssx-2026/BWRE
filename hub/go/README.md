# hub/go — BWRE/1 产物

| 产物 | 字节 | sha256(前32) |
| --- | --- | --- |
| bwre.exe | 2786816 | 7F13BC029091EB864D9E8808397F5434 |

构建命令：go -C code/go build -o ../../hub/go/bwre.exe ./cmd/bwre
运行命令：go -C code/go run ./cmd/bwre
工具链：go 1.27.3 windows/amd64
tier：full  status：verified

BWRE/1 引擎库：解析 scene → 整数千分比布局 → 逐像素命中测试 → 事件回放，输出 byte-exact 的 canonical 文本（L/H/O/S 行 + END）。库 API 见 code/go/。
