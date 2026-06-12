# PDF 批量转 Markdown 工具

基于 [MinerU (magic-pdf)](https://github.com/opendatalab/MinerU) 的批量文档转换脚本，支持 PDF/PPT/DOCX/图片一键转换为 Markdown 格式。

## 快速开始

```bash
# 1. 克隆
git clone https://github.com/Zero-000-7/open.git
cd open

# 2. 首次使用，初始化环境（创建 venv、安装依赖、下载模型约 3.5GB）
./pdf2md.sh --setup

# 3. 批量转换
./pdf2md.sh -i ./pdfs -o ./output
```

## 使用方式

```
用法: ./pdf2md.sh -i <输入目录> -o <输出目录> [选项]

必选参数:
  -i, --input DIR        输入目录（PDF/PPT/DOC/DOCX/PNG/JPG）
  -o, --output DIR       输出目录

可选参数:
  -m, --method MODE      解析模式: auto(默认) | txt | ocr
                            auto - 自动选择最佳方式
                            txt  - 文本提取（适合原生文字型 PDF）
                            ocr  - OCR 识别（适合扫描件/图片型 PDF）
  -l, --lang LANG        OCR 语言: ch_lite | en | ch_server | ...
  -r, --recursive        递归处理子目录
  -p, --parallel N       并行数量（默认: 1）
  -f, --flatten          展平输出：所有 MD 汇总到输出根目录
  --setup                初始化环境
  -h, --help             显示帮助
```

## 示例

```bash
# 基本用法
./pdf2md.sh -i ./documents -o ./output

# 扫描件 + 中文OCR + 展平输出
./pdf2md.sh -i ./scanned -o ./output -m ocr -l ch_lite -f

# 递归处理子目录 + 4文件并行
./pdf2md.sh -i ./docs -o ./output -r -p 4

# 英文文档 + txt模式（速度快）
./pdf2md.sh -i ./english_pdfs -o ./output -m txt -l en
```

## 功能特性

| 功能 | 说明 |
|---|---|
| 格式支持 | PDF、PPT、PPTX、DOC、DOCX、PNG、JPG、JPEG |
| 布局识别 | doclayout_yolo，自动识别标题/正文/图片/表格区域 |
| 公式识别 | MFD 公式检测 + MFR 公式解析 |
| 表格识别 | RapidTable，表格 → HTML |
| OCR | PP-OCRv5，支持中/英/日/韩等多语言 |
| 解析模式 | auto（自动）/ txt（文本型）/ ocr（扫描型） |
| 递归处理 | `-r` 递归子目录 |
| 并行加速 | `-p N` 多文件并行 |
| 展平输出 | `-f` 汇总 MD 到输出根目录 |
| 一键初始化 | `--setup` 自动创建 venv、安装依赖、下载模型 |

## 输出结构

```
output/
├── document1/
│   └── txt/
│       ├── document1.md          # 转换后的 Markdown
│       └── images/               # 提取的图片
├── document2/
│   └── txt/
│       ├── document2.md
│       └── images/
├── document1.md                  # -f 展平后
├── document2.md                  # -f 展平后
└── conversion_20260612_xxx.log   # 转换日志
```

## 环境要求

| 组件 | 要求 |
|---|---|
| 操作系统 | macOS / Linux |
| Python | 3.10、3.11、3.12 或 3.13（**不支持 3.14+**） |
| 磁盘空间 | 约 5GB（模型 3.5GB + 依赖 1GB） |
| 内存 | 建议 8GB+ |

## 依赖

`--setup` 会自动安装以下依赖：

- `magic-pdf` — MinerU 核心
- `opencv-python-headless` — 图像处理
- `ultralytics` — YOLO 模型推理
- `doclayout-yolo` — 版式检测
- `rapid-table` — 表格识别
- `shapely` / `pyclipper` — OCR 后处理
- `ftfy` — 文本修复

## 常见问题

**Q: Python 3.14 报错怎么办？**

安装 Python 3.12：
```bash
brew install python@3.12
```

**Q: 模型下载太慢？**

脚本默认从 ModelScope（国内源）下载。如需切换：
```bash
export MODELSCOPE_CACHE=~/.cache/mineru-models
```

**Q: 中文识别不出来？**

指定中文语言：
```bash
./pdf2md.sh -i ./pdfs -o ./output -l ch_lite
```

**Q: 公式/表格不需要识别？**

编辑 `~/.magic-pdf.json`，将 `formula-config.enable` 和 `table-config.enable` 设为 `false`。

## License

MIT
