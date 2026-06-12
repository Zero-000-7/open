#!/bin/bash
#===============================================================================
# PDF 批量转 Markdown (基于 MinerU CLI)
#===============================================================================
set -euo pipefail

# ---- 配置 ----
VENV_PATH="${MINERU_VENV:-$HOME/.venvs/mineru}"
MINERU="$VENV_PATH/bin/mineru"
METHOD="auto"
LANG=""
INPUT_DIR=""
OUTPUT_DIR=""
FLATTEN="false"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

usage() {
    cat << EOF
${GREEN}PDF 批量转 Markdown${NC} — MinerU CLI

${YELLOW}用法:${NC} $0 -i <输入目录> -o <输出目录> [选项]

${YELLOW}选项:${NC}
  -i, --input DIR       输入目录
  -o, --output DIR      输出目录
  -m, --method MODE     auto | txt | ocr（默认 auto）
  -l, --lang LANG       ch_lite | en | ...（默认自动）
  -f, --flatten         展平输出到根目录
  -h, --help            显示帮助

${YELLOW}示例:${NC}
  $0 -i ./pdfs -o ./output
  $0 -i ./pdfs -o ./output -m ocr -l ch_lite -f
EOF
    exit 0
}

# ---- 参数解析 ----
while [[ $# -gt 0 ]]; do
    case $1 in
        -i|--input)  INPUT_DIR="$2"; shift 2 ;;
        -o|--output) OUTPUT_DIR="$2"; shift 2 ;;
        -m|--method)
            case "$2" in auto|txt|ocr) METHOD="$2" ;; *)
                echo -e "${RED}错误: -m 仅支持 auto/txt/ocr${NC}"; exit 1 ;;
            esac; shift 2 ;;
        -l|--lang)   LANG="$2"; shift 2 ;;
        -f|--flatten) FLATTEN="true"; shift ;;
        -h|--help) usage ;;
        *) echo -e "${RED}未知参数: $1${NC}"; usage ;;
    esac
done

# ---- 校验 ----
[[ -z "$INPUT_DIR" ]] && { echo -e "${RED}请指定输入目录 (-i)${NC}"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo -e "${RED}请指定输出目录 (-o)${NC}"; usage; }
[[ ! -d "$INPUT_DIR" ]] && { echo -e "${RED}输入目录不存在: ${INPUT_DIR}${NC}"; exit 1; }
[[ ! -f "$MINERU" ]] && { echo -e "${RED}mineru 未找到: ${MINERU}${NC}"; exit 1; }

mkdir -p "$OUTPUT_DIR"
LOG_FILE="$OUTPUT_DIR/conversion_$(date +%Y%m%d_%H%M%S).log"
START_TIME=$(date +%s)

echo -e "${BLUE}===============================================${NC}"
echo -e "${BLUE}  PDF → MD 批量转换${NC}"
echo -e "${BLUE}===============================================${NC}"
echo -e "mineru: ${GREEN}$($MINERU --version 2>&1)${NC}"
echo -e "输入:   ${GREEN}${INPUT_DIR}${NC}"
echo -e "输出:   ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "模式:   ${GREEN}${METHOD}${NC}  语言: ${GREEN}${LANG:-自动}${NC}"
echo -e "${BLUE}-----------------------------------------------${NC}"

# ---- 构建参数 ----
ARGS=(-p "$INPUT_DIR" -o "$OUTPUT_DIR" -b pipeline -m "$METHOD")
[[ -n "$LANG" ]] && ARGS+=(-l "$LANG")

echo -e "${CYAN}🚀 处理中...${NC}"
echo ""

if "$MINERU" "${ARGS[@]}" >> "$LOG_FILE" 2>&1; then
    echo -e "${GREEN}✅ 转换完成${NC}"
else
    echo -e "${RED}❌ 出错，日志: ${LOG_FILE}${NC}"
    echo ""
    echo "最后 20 行日志："
    tail -20 "$LOG_FILE"
    exit 1
fi

# ---- 展平 ----
if [[ "$FLATTEN" == "true" ]]; then
    echo ""
    echo -e "${CYAN}展平输出...${NC}"
    count=0
    while IFS= read -r -d '' md; do
        base=$(basename "$md")
        target="$OUTPUT_DIR/$base"
        if [[ "$md" != "$target" ]]; then
            cp "$md" "$target" 2>/dev/null && ((count++)) || true
        fi
    done < <(find "$OUTPUT_DIR" -name "*.md" ! -name "README.md" -print0 2>/dev/null)
    echo -e "${GREEN}✓ 展平 ${count} 个文件${NC}"
fi

# ---- 汇总 ----
ELAPSED=$(($(date +%s) - START_TIME))
MD_COUNT=$(find "$OUTPUT_DIR" -name "*.md" ! -name "README.md" 2>/dev/null | wc -l | tr -d ' ')
echo ""
echo -e "${BLUE}===============================================${NC}"
echo -e "  生成 ${GREEN}${MD_COUNT}${NC} 个 Markdown，耗时 ${ELAPSED} 秒"
echo -e "  输出: ${OUTPUT_DIR}"
echo -e "${BLUE}===============================================${NC}"
