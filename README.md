# PDF 批量转 Markdown

基于 [MinerU](https://github.com/opendatalab/MinerU) CLI 的批量文档转换。

## 前提

已安装 MinerU，默认路径 `~/.venvs/mineru/bin/mineru`。可通过环境变量覆盖：

```bash
export MINERU_VENV=/path/to/your/venv
```

## 使用

### 命令行

```bash
# 基本用法
./pdf2md.sh -i ./pdfs -o ./output

# OCR 模式 + 中文
./pdf2md.sh -i ./scanned -o ./output -m ocr -l ch_lite

# 展平输出
./pdf2md.sh -i ./pdfs -o ./output -f
```

### 双击运行

双击 `start.command`，按提示拖入 PDF 目录即可。

## 选项

| 参数 | 说明 | 默认 |
|------|------|------|
| `-i` | 输入目录 | 必填 |
| `-o` | 输出目录 | 必填 |
| `-m` | 模式：auto / txt / ocr | auto |
| `-l` | OCR 语言：ch_lite / en / ... | 自动 |
| `-f` | 展平输出 | 否 |
| `-h` | 帮助 | — |

## 输出

```
output/
├── doc1/txt/doc1.md
├── doc2/txt/doc2.md
├── doc1.md          # -f 展平后
└── doc2.md          # -f 展平后
```
