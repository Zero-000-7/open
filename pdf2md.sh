#!/bin/bash
#===============================================================================
# PDF 批量转 Markdown (基于 MinerU/magic-pdf)
#===============================================================================
# 用法: ./pdf2md.sh -i <输入目录> -o <输出目录> [选项]
#===============================================================================
set -euo pipefail

# ---- 配置 ----
VENV_PATH="${MINERU_VENV:-$HOME/mineru-venv}"
CONFIG_FILE="$HOME/magic-pdf.json"
MODELS_DIR="$HOME/.cache/mineru-models/opendatalab/PDF-Extract-Kit-1.0/models"
MODELS_REPO="opendatalab/PDF-Extract-Kit-1.0"
METHOD="auto"
LANG=""
RECURSIVE="false"
PARALLEL=1
INPUT_DIR=""
OUTPUT_DIR=""
FLATTEN="false"

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

usage() {
    cat << EOF
${GREEN}PDF 批量转 Markdown 工具${NC} — 基于 MinerU (magic-pdf)

${YELLOW}用法:${NC} $0 -i <输入目录> -o <输出目录> [选项]

${YELLOW}选项:${NC}
  -i, --input DIR       输入目录
  -o, --output DIR      输出目录
  -m, --method MODE     解析模式: auto | txt | ocr（默认 auto）
  -l, --lang LANG       OCR 语言: ch_lite | en | ...（默认自动）
  -r, --recursive       递归处理子目录
  -p, --parallel N      并行数量（默认 1）
  -f, --flatten         展平输出到输出根目录
  --setup               初始化环境
  -h, --help            显示帮助

${YELLOW}示例:${NC}
  $0 -i ./pdfs -o ./output
  $0 -i ./pdfs -o ./output -m ocr -l ch_lite -f
EOF
    exit 0
}

# ---- 初始化环境 ----
setup_environment() {
    echo -e "${BLUE}===============================================${NC}"
    echo -e "${BLUE}  MinerU 环境初始化${NC}"
    echo -e "${BLUE}===============================================${NC}"

    PYTHON=""
    for py in python3.12 python3.11 python3.10 python3.13; do
        if command -v "$py" &>/dev/null; then
            ver=$("$py" --version 2>&1 | grep -oE '[0-9]+\.[0-9]+')
            major=$(echo "$ver" | cut -d. -f1)
            minor=$(echo "$ver" | cut -d. -f2)
            if [[ "$major" -eq 3 && "$minor" -ge 10 && "$minor" -le 13 ]]; then
                PYTHON="$py"; break
            fi
        fi
    done
    if [[ -z "$PYTHON" ]]; then
        echo -e "${RED}错误: 需要 Python 3.10-3.13${NC}"
        echo "建议: brew install python@3.12"
        exit 1
    fi
    echo -e "${GREEN}✓ Python:${NC} $PYTHON ($($PYTHON --version))"

    if [[ ! -f "$VENV_PATH/bin/activate" ]]; then
        echo -e "${YELLOW}创建虚拟环境: ${VENV_PATH}${NC}"
        $PYTHON -m venv "$VENV_PATH"
    fi
    source "$VENV_PATH/bin/activate"
    echo -e "${GREEN}✓ 虚拟环境${NC}"

    echo -e "${YELLOW}安装依赖...${NC}"
    pip install -q magic-pdf opencv-python-headless openai ultralytics \
        doclayout-yolo rapid-table shapely pyclipper ftfy 2>&1 | tail -1
    echo -e "${GREEN}✓ 依赖安装完成${NC}"

    if [[ ! -f "$CONFIG_FILE" ]]; then
        cat > "$CONFIG_FILE" << 'CONFEOF'
{
    "bucket_info": {"": ["", "", ""]},
    "models-dir": "MODELS_DIR_PLACEHOLDER",
    "device-mode": "cpu",
    "table-config": {"model": "rapid_table", "enable": true, "max_time": 400},
    "layout-config": {"model": "doclayout_yolo"},
    "formula-config": {"mfd_model": "yolo_v8_mfd", "mfr_model": "unimernet_small", "enable": false},
    "latex-delimiter-config": null,
    "llm-aided-config": null
}
CONFEOF
        sed -i '' "s|MODELS_DIR_PLACEHOLDER|$MODELS_DIR|" "$CONFIG_FILE"
        echo -e "${GREEN}✓ 配置: ${CONFIG_FILE}${NC}"
    else
        echo -e "${GREEN}✓ 配置已存在${NC}"
    fi

    echo ""
    echo -e "${YELLOW}下载模型 (约 3.5GB，仅首次)...${NC}"
    if [[ -d "$MODELS_DIR/Layout" && -d "$MODELS_DIR/OCR" ]]; then
        echo -e "${GREEN}✓ 模型已存在，跳过下载${NC}"
    else
        python3 -c "
from modelscope import snapshot_download
import os
dest = os.path.expanduser('$MODELS_DIR')
os.makedirs(os.path.dirname(dest), exist_ok=True)
snapshot_download('$MODELS_REPO', cache_dir=os.path.dirname(dest))
" 2>&1 || {
            echo -e "${RED}模型下载失败，请重试${NC}"; exit 1
        }
        echo -e "${GREEN}✓ 模型下载完成${NC}"
    fi

    # PyTorch 兼容性补丁
    local patch_file="$VENV_PATH/lib/python3.12/site-packages/doclayout_yolo/nn/tasks.py"
    if [[ -f "$patch_file" ]]; then
        sed -i '' 's/ckpt = torch.load(file, map_location="cpu")/ckpt = torch.load(file, map_location="cpu", weights_only=False)/' "$patch_file" 2>/dev/null || true
    fi

    # rapid-table API 兼容性补丁
    local table_file="$VENV_PATH/lib/python3.12/site-packages/magic_pdf/model/sub_modules/table/rapidtable/rapid_table.py"
    if [[ -f "$table_file" ]]; then
        sed -i '' 's/model_path=slanet_plus_model_path/model_dir_or_path=slanet_plus_model_path/' "$table_file" 2>/dev/null || true
    fi

    echo ""
    echo -e "${GREEN}✅ 初始化完成！${NC}"
    exit 0
}

# ---- 参数解析 ----
while [[ $# -gt 0 ]]; do
    case $1 in
        --setup) setup_environment ;;
        -i|--input)  INPUT_DIR="$2"; shift 2 ;;
        -o|--output) OUTPUT_DIR="$2"; shift 2 ;;
        -m|--method)
            case "$2" in auto|txt|ocr) METHOD="$2" ;; *)
                echo -e "${RED}错误: -m 仅支持 auto/txt/ocr${NC}"; exit 1 ;;
            esac; shift 2 ;;
        -l|--lang)      LANG="$2"; shift 2 ;;
        -r|--recursive) RECURSIVE="true"; shift ;;
        -p|--parallel)  PARALLEL="$2"; shift 2 ;;
        -f|--flatten)   FLATTEN="true"; shift ;;
        -h|--help) usage ;;
        *) echo -e "${RED}未知参数: $1${NC}"; usage ;;
    esac
done

# ---- 校验 ----
[[ -z "$INPUT_DIR" ]] && { echo -e "${RED}错误: 请指定输入目录 (-i)${NC}"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo -e "${RED}错误: 请指定输出目录 (-o)${NC}"; usage; }
[[ ! -d "$INPUT_DIR" ]] && { echo -e "${RED}错误: 输入目录不存在: ${INPUT_DIR}${NC}"; exit 1; }

# ---- 激活环境 ----
if [[ -f "$VENV_PATH/bin/activate" ]]; then
    source "$VENV_PATH/bin/activate"
else
    echo -e "${RED}错误: 请先运行: $0 --setup${NC}"; exit 1
fi
command -v magic-pdf &>/dev/null || { echo -e "${RED}错误: 请先运行: $0 --setup${NC}"; exit 1; }

mkdir -p "$OUTPUT_DIR"
LOG_FILE="$OUTPUT_DIR/conversion_$(date +%Y%m%d_%H%M%S).log"
START_TIME=$(date +%s)

echo -e "${BLUE}===============================================${NC}"
echo -e "${BLUE}  PDF → MD 批量转换${NC}"
echo -e "${BLUE}===============================================${NC}"
echo -e "输入: ${GREEN}${INPUT_DIR}${NC}"
echo -e "输出: ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "模式: ${GREEN}${METHOD}${NC}  语言: ${GREEN}${LANG:-自动}${NC}  并行: ${GREEN}${PARALLEL}${NC}"
echo -e "日志: ${GREEN}${LOG_FILE}${NC}"
echo -e "${BLUE}-----------------------------------------------${NC}"

# ---- 核心：magic-pdf 原生支持目录输入，内部批量处理 ----
magic_args=(-p "$INPUT_DIR" -o "$OUTPUT_DIR" -m "$METHOD")
[[ -n "$LANG" ]] && magic_args+=(-l "$LANG")

echo -e "${CYAN}🚀 magic-pdf 处理中...${NC}"
echo ""

if magic-pdf "${magic_args[@]}" >> "$LOG_FILE" 2>&1; then
    echo -e "${GREEN}✅ 转换完成${NC}"
else
    echo -e "${RED}❌ 转换出错，详见: ${LOG_FILE}${NC}"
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
echo -e "  生成 ${GREEN}${MD_COUNT}${NC} 个 Markdown 文件"
echo -e "  耗时: ${ELAPSED} 秒"
echo -e "  输出: ${OUTPUT_DIR}"
echo -e "${BLUE}===============================================${NC}"
