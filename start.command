#!/bin/bash
#===============================================================================
# pdf2md 交互式启动工具 (macOS 双击运行版)
#===============================================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONVERTER="$SCRIPT_DIR/pdf2md.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

# ---- 清理拖拽路径：去除转义、引号、尾部空格 ----
clean_path() {
    local raw="$1"
    # 去掉首尾空白
    raw="$(echo -n "$raw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    # 去掉首尾引号（单引号/双引号）
    raw="${raw#"${raw%%[!\"]*}"}"
    raw="${raw%"${raw##*[!\"]}"}"
    raw="${raw#"${raw%%[!\']*}"}"
    raw="${raw%"${raw##*[!\']}"}"
    # 将 \ 转义的空格还原（拖拽产生的）
    raw="${raw//\\ / }"
    echo "$raw"
}

clear
cat << "EOF"
╔══════════════════════════════════════════════╗
║                                              ║
║     PDF → Markdown  批量转换工具              ║
║     基于 MinerU (magic-pdf)                  ║
║                                              ║
╚══════════════════════════════════════════════╝
EOF

# ---- 检查环境 ----
VENV_PATH="${MINERU_VENV:-$HOME/mineru-venv}"
if [[ ! -f "$VENV_PATH/bin/activate" ]] || ! source "$VENV_PATH/bin/activate" 2>/dev/null || ! command -v magic-pdf &>/dev/null; then
    echo ""
    echo -e "${YELLOW}⚠ 环境未初始化，即将运行 --setup ...${NC}"
    echo ""
    bash "$CONVERTER" --setup
    echo ""
    echo -e "${GREEN}初始化完成，按回车继续转换...${NC}"
    read -r
    clear
fi

# ---- 第一步：输入目录 ----
echo ""
echo -e "${BOLD}📂 第一步：选择要转换的 PDF 所在目录${NC}"
echo -e "${CYAN}（可直接拖拽文件夹到此处，然后按回车）${NC}"
echo ""
printf "输入目录路径: "
read -re INPUT_RAW
INPUT_DIR=$(clean_path "$INPUT_RAW")

while [[ -z "$INPUT_DIR" || ! -d "$INPUT_DIR" ]]; do
    echo -e "${RED}目录不存在，请重新拖拽或输入${NC}"
    printf "输入目录路径: "
    read -re INPUT_RAW
    INPUT_DIR=$(clean_path "$INPUT_RAW")
done

# 快速统计
FILE_COUNT=$(find "$INPUT_DIR" -maxdepth 1 -type f \( -iname "*.pdf" -o -iname "*.ppt" -o -iname "*.pptx" -o -iname "*.doc" -o -iname "*.docx" -o -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) 2>/dev/null | wc -l | tr -d ' ')
echo -e "${GREEN}✓ 找到 ${FILE_COUNT} 个可转换文件${NC}"

# ---- 第二步：输出目录 ----
echo ""
echo -e "${BOLD}📁 第二步：选择 Markdown 输出目录${NC}"
echo -e "${CYAN}直接回车 = 默认创建 \"${INPUT_DIR}/output\"${NC}"
echo ""
printf "输出目录路径 [默认: %s/output]: " "$INPUT_DIR"
read -re OUTPUT_RAW
OUTPUT_DIR=$(clean_path "$OUTPUT_RAW")
[[ -z "$OUTPUT_DIR" ]] && OUTPUT_DIR="${INPUT_DIR}/output"
mkdir -p "$OUTPUT_DIR"
echo -e "${GREEN}✓ 输出目录: ${OUTPUT_DIR}${NC}"

# ---- 第三步：解析模式 ----
echo ""
echo -e "${BOLD}⚙️  第三步：选择解析模式${NC}"
echo ""
echo "  1) auto  — 自动判断（推荐）"
echo "  2) txt   — 文本提取（文字型 PDF，快）"
echo "  3) ocr   — OCR 识别（扫描件、图片型 PDF）"
echo ""
printf "请选择 [1-3，默认 1]: "
read -r MODE_CHOICE
case "${MODE_CHOICE:-1}" in
    1) METHOD="auto" ;;
    2) METHOD="txt" ;;
    3) METHOD="ocr" ;;
    *) METHOD="auto" ;;
esac
echo -e "${GREEN}✓ 解析模式: ${METHOD}${NC}"

# ---- 第四步：语言 ----
echo ""
echo -e "${BOLD}🌐 第四步：OCR 语言${NC}"
echo ""
echo "  1) ch_lite    — 简体中文（默认，快）"
echo "  2) ch_server  — 简体中文（高精度，慢）"
echo "  3) en         — 英文"
echo "  4) korean     — 韩文"
echo "  5) japan      — 日文"
echo "  6) 不指定"
echo ""
printf "请选择 [1-6，默认 1]: "
read -r LANG_CHOICE
case "${LANG_CHOICE:-1}" in
    1) LANG="ch_lite" ;;
    2) LANG="ch_server" ;;
    3) LANG="en" ;;
    4) LANG="korean" ;;
    5) LANG="japan" ;;
    6) LANG="" ;;
    *) LANG="ch_lite" ;;
esac
echo -e "${GREEN}✓ 语言: ${LANG:-自动}${NC}"

# ---- 第五步：额外选项 ----
echo ""
echo -e "${BOLD}🔧 第五步：额外选项${NC}"
echo ""

printf "递归处理子目录？[y/N]: "
read -r RECURSIVE_CHOICE
RECURSIVE_FLAG=""
[[ "$RECURSIVE_CHOICE" =~ ^[Yy]$ ]] && RECURSIVE_FLAG="-r"

printf "展平输出（MD 汇总到输出根目录）？[y/N]: "
read -r FLATTEN_CHOICE
FLATTEN_FLAG=""
[[ "$FLATTEN_CHOICE" =~ ^[Yy]$ ]] && FLATTEN_FLAG="-f"

printf "并行数量 [默认 1，建议 2-4]: "
read -r PARALLEL_NUM
PARALLEL_FLAG=""
[[ -n "$PARALLEL_NUM" && "$PARALLEL_NUM" =~ ^[0-9]+$ && "$PARALLEL_NUM" -gt 1 ]] && PARALLEL_FLAG="-p $PARALLEL_NUM"

echo ""
echo -e "${GREEN}✓ 递归: $([[ -n "$RECURSIVE_FLAG" ]] && echo "是" || echo "否")${NC}"
echo -e "${GREEN}✓ 展平: $([[ -n "$FLATTEN_FLAG" ]] && echo "是" || echo "否")${NC}"
echo -e "${GREEN}✓ 并行: ${PARALLEL_NUM:-1}${NC}"

# ---- 确认 ----
echo ""
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo -e "${BOLD}📋 转换任务确认${NC}"
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo -e "  输入: ${GREEN}${INPUT_DIR}${NC}  (${FILE_COUNT} 个文件)"
echo -e "  输出: ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "  模式: ${GREEN}${METHOD}${NC}"
echo -e "  语言: ${GREEN}${LANG:-自动}${NC}"
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo ""

printf "确认执行？[Y/n]: "
read -r CONFIRM
[[ "$CONFIRM" =~ ^[Nn]$ ]] && { echo -e "${YELLOW}已取消${NC}"; echo ""; read -rp "按回车退出..."; exit 0; }

# ---- 执行 ----
echo ""
echo -e "${CYAN}🚀 开始转换（${FILE_COUNT} 个文件）...${NC}"
echo ""

# 大量文件时，magic-pdf 直接传目录比逐个传文件快得多
ARGS=(-i "$INPUT_DIR" -o "$OUTPUT_DIR" -m "$METHOD")
[[ -n "$LANG" ]] && ARGS+=(-l "$LANG")
[[ -n "$RECURSIVE_FLAG" ]] && ARGS+=($RECURSIVE_FLAG)
[[ -n "$FLATTEN_FLAG" ]] && ARGS+=($FLATTEN_FLAG)
[[ -n "$PARALLEL_FLAG" ]] && ARGS+=($PARALLEL_FLAG)

bash "$CONVERTER" "${ARGS[@]}"
EXIT_CODE=$?

echo ""
if [[ $EXIT_CODE -eq 0 ]]; then
    echo -e "${GREEN}✅ 全部完成！打开输出目录:${NC}"
    echo -e "${CYAN}open \"${OUTPUT_DIR}\"${NC}"
    open "$OUTPUT_DIR"
else
    echo -e "${RED}❌ 出错，日志: ${OUTPUT_DIR}/conversion_*.log${NC}"
fi

echo ""
read -rp "按回车退出..."
exit $EXIT_CODE
