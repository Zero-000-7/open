#!/bin/bash
#===============================================================================
# pdf2md 交互式启动工具
#===============================================================================
# 双击运行或在终端执行: ./start.sh
#===============================================================================

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONVERTER="$SCRIPT_DIR/pdf2md.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

clear
cat << "EOF"
╔══════════════════════════════════════════════╗
║                                              ║
║     PDF → Markdown  批量转换工具              ║
║     基于 MinerU (magic-pdf)                  ║
║                                              ║
╚══════════════════════════════════════════════╝
EOF

# ---- 检查脚本 ----
if [[ ! -f "$CONVERTER" ]]; then
    echo -e "${RED}错误: 找不到 pdf2md.sh，请放回同目录${NC}"
    read -rp "按回车退出..."
    exit 1
fi

# ---- 检查环境 ----
VENV_PATH="${MINERU_VENV:-$HOME/mineru-venv}"
if [[ ! -f "$VENV_PATH/bin/activate" ]] || ! source "$VENV_PATH/bin/activate" 2>/dev/null || ! command -v magic-pdf &>/dev/null; then
    echo -e "${YELLOW}⚠ 环境未初始化，即将运行 --setup ...${NC}"
    echo ""
    bash "$CONVERTER" --setup
    echo ""
    echo -e "${GREEN}初始化完成，按回车继续转换...${NC}"
    read -r
fi

# ---- 选择输入目录 ----
echo ""
echo -e "${BOLD}📂 第一步：选择要转换的 PDF 所在目录${NC}"
echo -e "${CYAN}（可直接拖拽文件夹到此处）${NC}"
echo ""
read -rp "输入目录路径: " INPUT_DIR
INPUT_DIR="${INPUT_DIR//\'/}"   # 去掉拖拽可能产生的引号
INPUT_DIR="${INPUT_DIR//\"/}"
INPUT_DIR="${INPUT_DIR%"${INPUT_DIR##*[![:space:]]}"}"  # 去掉尾部空格

while [[ -z "$INPUT_DIR" || ! -d "$INPUT_DIR" ]]; do
    echo -e "${RED}目录不存在，请重新输入${NC}"
    read -rp "输入目录路径: " INPUT_DIR
    INPUT_DIR="${INPUT_DIR//\'/}"
    INPUT_DIR="${INPUT_DIR//\"/}"
    INPUT_DIR="${INPUT_DIR%"${INPUT_DIR##*[![:space:]]}"}"
done

# 统计文件数
FILE_COUNT=$(find "$INPUT_DIR" -maxdepth 1 -type f \( -iname "*.pdf" -o -iname "*.ppt" -o -iname "*.pptx" -o -iname "*.doc" -o -iname "*.docx" -o -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) 2>/dev/null | wc -l | tr -d ' ')
echo -e "${GREEN}✓ 找到 ${FILE_COUNT} 个可转换文件${NC}"

# ---- 选择输出目录 ----
echo ""
echo -e "${BOLD}📁 第二步：选择 Markdown 输出目录${NC}"
echo -e "${CYAN}（直接回车使用默认: ${INPUT_DIR}/output）${NC}"
echo ""
read -rp "输出目录路径 [默认: ${INPUT_DIR}/output]: " OUTPUT_DIR
OUTPUT_DIR="${OUTPUT_DIR//\'/}"
OUTPUT_DIR="${OUTPUT_DIR//\"/}"
OUTPUT_DIR="${OUTPUT_DIR%"${OUTPUT_DIR##*[![:space:]]}"}"

if [[ -z "$OUTPUT_DIR" ]]; then
    OUTPUT_DIR="${INPUT_DIR}/output"
fi
mkdir -p "$OUTPUT_DIR"
echo -e "${GREEN}✓ 输出目录: ${OUTPUT_DIR}${NC}"

# ---- 选择解析模式 ----
echo ""
echo -e "${BOLD}⚙️  第三步：选择解析模式${NC}"
echo ""
echo "  1) auto  — 自动判断（推荐，适合混合类型）"
echo "  2) txt   — 文本提取（适合原生文字型 PDF，速度快）"
echo "  3) ocr   — OCR 识别（适合扫描件、图片型 PDF）"
echo ""
read -rp "请选择 [1-3，默认 1]: " MODE_CHOICE

case "${MODE_CHOICE:-1}" in
    1) METHOD="auto" ;;
    2) METHOD="txt" ;;
    3) METHOD="ocr" ;;
    *) METHOD="auto" ;;
esac
echo -e "${GREEN}✓ 解析模式: ${METHOD}${NC}"

# ---- 选择语言 ----
echo ""
echo -e "${BOLD}🌐 第四步：选择文档语言（用于 OCR）${NC}"
echo ""
echo "  1) ch_lite — 简体中文（默认）"
echo "  2) ch_server — 简体中文（高精度，更慢）"
echo "  3) en — 英文"
echo "  4) korean — 韩文"
echo "  5) japan — 日文"
echo "  6) 不指定"
echo ""
read -rp "请选择 [1-6，默认 1]: " LANG_CHOICE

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

# ---- 额外选项 ----
echo ""
echo -e "${BOLD}🔧 第五步：额外选项${NC}"
echo ""

read -rp "递归处理子目录？[y/N]: " RECURSIVE_CHOICE
RECURSIVE_FLAG=""
if [[ "$RECURSIVE_CHOICE" =~ ^[Yy]$ ]]; then
    RECURSIVE_FLAG="-r"
    echo -e "${GREEN}✓ 递归: 是${NC}"
else
    echo -e "${GREEN}✓ 递归: 否${NC}"
fi

read -rp "展平输出（将所有 MD 汇总到输出根目录）？[y/N]: " FLATTEN_CHOICE
FLATTEN_FLAG=""
if [[ "$FLATTEN_CHOICE" =~ ^[Yy]$ ]]; then
    FLATTEN_FLAG="-f"
    echo -e "${GREEN}✓ 展平: 是${NC}"
else
    echo -e "${GREEN}✓ 展平: 否${NC}"
fi

read -rp "并行处理数量 [默认 1]: " PARALLEL_NUM
PARALLEL_FLAG=""
if [[ -n "$PARALLEL_NUM" && "$PARALLEL_NUM" =~ ^[0-9]+$ && "$PARALLEL_NUM" -gt 1 ]]; then
    PARALLEL_FLAG="-p $PARALLEL_NUM"
    echo -e "${GREEN}✓ 并行: ${PARALLEL_NUM}${NC}"
else
    echo -e "${GREEN}✓ 并行: 1${NC}"
fi

# ---- 确认并执行 ----
echo ""
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo -e "${BOLD}📋 转换任务确认${NC}"
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo -e "  输入:   ${GREEN}${INPUT_DIR}${NC}  (${FILE_COUNT} 个文件)"
echo -e "  输出:   ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "  模式:   ${GREEN}${METHOD}${NC}"
echo -e "  语言:   ${GREEN}${LANG:-自动}${NC}"
echo -e "  递归:   ${GREEN}$([[ -n "$RECURSIVE_FLAG" ]] && echo "是" || echo "否")${NC}"
echo -e "  展平:   ${GREEN}$([[ -n "$FLATTEN_FLAG" ]] && echo "是" || echo "否")${NC}"
echo -e "  并行:   ${GREEN}${PARALLEL_NUM:-1}${NC}"
echo -e "${BLUE}══════════════════════════════════════════════${NC}"
echo ""

read -rp "确认执行？[Y/n]: " CONFIRM
if [[ "$CONFIRM" =~ ^[Nn]$ ]]; then
    echo -e "${YELLOW}已取消${NC}"
    exit 0
fi

# ---- 构建参数 ----
ARGS=(-i "$INPUT_DIR" -o "$OUTPUT_DIR" -m "$METHOD")
[[ -n "$LANG" ]] && ARGS+=(-l "$LANG")
[[ -n "$RECURSIVE_FLAG" ]] && ARGS+=($RECURSIVE_FLAG)
[[ -n "$FLATTEN_FLAG" ]] && ARGS+=($FLATTEN_FLAG)
[[ -n "$PARALLEL_FLAG" ]] && ARGS+=($PARALLEL_FLAG)

echo ""
echo -e "${CYAN}🚀 开始转换...${NC}"
echo ""

bash "$CONVERTER" "${ARGS[@]}"

EXIT_CODE=$?
echo ""
if [[ $EXIT_CODE -eq 0 ]]; then
    echo -e "${GREEN}✅ 全部完成！${NC}"
    echo -e "打开输出目录: ${CYAN}open \"${OUTPUT_DIR}\"${NC}"
else
    echo -e "${RED}❌ 转换过程中出现错误，请查看日志${NC}"
fi

echo ""
read -rp "按回车退出..."
exit $EXIT_CODE
