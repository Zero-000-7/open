#!/bin/bash
#===============================================================================
# PDF → MD 交互式启动 (双击运行)
#===============================================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONVERTER="$SCRIPT_DIR/pdf2md.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

clean_path() {
    local raw="$1"
    raw="$(echo -n "$raw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    raw="${raw//\\ / }"
    raw="${raw//\'/}"
    raw="${raw//\"/}"
    echo "$raw"
}

clear
cat << "EOF"
╔══════════════════════════════════════════════╗
║                                              ║
║     PDF → Markdown  批量转换                  ║
║     MinerU CLI                                ║
║                                              ║
╚══════════════════════════════════════════════╝
EOF

# 检查 mineru
MINERU="$HOME/.venvs/mineru/bin/mineru"
if [[ -f "$MINERU" ]]; then
    echo -e "${GREEN}✓ MinerU $($MINERU --version 2>&1)${NC}"
else
    echo -e "${RED}✗ MinerU 未找到: ${MINERU}${NC}"
    echo "请先安装 MinerU 或设置 MINERU_VENV 环境变量"
    read -rp "按回车退出..."
    exit 1
fi

# 1. 输入目录
echo ""
echo -e "${BOLD}📂 第一步：PDF 所在目录${NC}"
echo -e "${CYAN}（拖拽文件夹到此处后按回车）${NC}"
echo ""
printf "输入目录: "
read -re INPUT_RAW
INPUT_DIR=$(clean_path "$INPUT_RAW")
while [[ -z "$INPUT_DIR" || ! -d "$INPUT_DIR" ]]; do
    echo -e "${RED}目录不存在，请重新拖拽${NC}"
    printf "输入目录: "
    read -re INPUT_RAW
    INPUT_DIR=$(clean_path "$INPUT_RAW")
done
FILE_COUNT=$(find "$INPUT_DIR" -maxdepth 1 -type f \( -iname "*.pdf" -o -iname "*.ppt" -o -iname "*.pptx" -o -iname "*.doc" -o -iname "*.docx" -o -iname "*.png" -o -iname "*.jpg" \) 2>/dev/null | wc -l | tr -d ' ')
echo -e "${GREEN}✓ ${FILE_COUNT} 个文件${NC}"

# 2. 输出目录
echo ""
echo -e "${BOLD}📁 第二步：输出目录${NC}"
echo -e "${CYAN}直接回车 = ${INPUT_DIR}/output${NC}"
echo ""
printf "输出目录 [默认: %s/output]: " "$INPUT_DIR"
read -re OUTPUT_RAW
OUTPUT_DIR=$(clean_path "$OUTPUT_RAW")
[[ -z "$OUTPUT_DIR" ]] && OUTPUT_DIR="${INPUT_DIR}/output"
mkdir -p "$OUTPUT_DIR"
echo -e "${GREEN}✓ ${OUTPUT_DIR}${NC}"

# 3. 解析模式
echo ""
echo -e "${BOLD}⚙️  第三步：解析模式${NC}"
echo ""
echo "  1) auto — 自动判断（推荐）"
echo "  2) txt  — 文本提取（文字型 PDF）"
echo "  3) ocr  — OCR 识别（扫描件）"
echo ""
printf "选择 [1-3，默认 1]: "
read -r MODE
case "${MODE:-1}" in
    1) METHOD="auto" ;;  2) METHOD="txt" ;;  3) METHOD="ocr" ;;
    *) METHOD="auto" ;;
esac

# 4. 语言
echo ""
echo -e "${BOLD}🌐 第四步：OCR 语言${NC}"
echo "  1) ch_lite   2) ch_server   3) en   4) 自动"
printf "选择 [1-4，默认 1]: "
read -r LANG_CHOICE
case "${LANG_CHOICE:-1}" in
    1) LANG="ch_lite" ;;  2) LANG="ch_server" ;;  3) LANG="en" ;;  *) LANG="" ;;
esac

# 5. 展平
echo ""
printf "展平输出（MD 汇总到根目录）？[y/N]: "
read -r FLAT
FLAT_FLAG=""
[[ "$FLAT" =~ ^[Yy]$ ]] && FLAT_FLAG="-f"

# 确认
echo ""
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo -e "  输入: ${GREEN}${INPUT_DIR}${NC} (${FILE_COUNT} 文件)"
echo -e "  输出: ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "  模式: ${GREEN}${METHOD}${NC}  语言: ${GREEN}${LANG:-自动}${NC}"
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo ""
printf "确认执行？[Y/n]: "
read -r CONFIRM
[[ "$CONFIRM" =~ ^[Nn]$ ]] && { echo "已取消"; read -rp "按回车退出..."; exit 0; }

# 执行
ARGS=(-i "$INPUT_DIR" -o "$OUTPUT_DIR" -m "$METHOD")
[[ -n "$LANG" ]] && ARGS+=(-l "$LANG")
[[ -n "$FLAT_FLAG" ]] && ARGS+=($FLAT_FLAG)

echo ""
bash "$CONVERTER" "${ARGS[@]}"
echo ""
read -rp "按回车退出..."
