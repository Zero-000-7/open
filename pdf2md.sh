#!/bin/bash
#===============================================================================
# PDF 批量转 Markdown 脚本 (基于 MinerU/magic-pdf)
#===============================================================================
# 用法: ./pdf2md.sh -i <输入目录> -o <输出目录> [选项]
#
# 首次使用请先运行: ./pdf2md.sh --setup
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

# ---- 颜色 ----
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

# ---- 帮助 ----
usage() {
    cat << EOF
${GREEN}PDF 批量转 Markdown 工具${NC} — 基于 MinerU (magic-pdf)

${YELLOW}用法:${NC} $0 -i <输入目录> -o <输出目录> [选项]

${YELLOW}选项:${NC}
  -i, --input DIR       输入目录（PDF/PPT/DOC/DOCX/PNG/JPG）
  -o, --output DIR      输出目录
  -m, --method MODE     解析模式: auto(默认) | txt | ocr
  -l, --lang LANG       OCR 语言: ch_lite(默认中文) | en | ch_server | ...
  -r, --recursive       递归处理子目录
  -p, --parallel N      并行数量（默认: 1）
  -f, --flatten         展平输出：将所有 MD 文件汇总到输出根目录
  --setup               初始化环境（下载模型、创建配置）
  -h, --help            显示帮助

${YELLOW}快速开始:${NC}
  # 首次使用，一键初始化
  $0 --setup

  # 批量转换
  $0 -i ./pdfs -o ./output
  $0 -i ./pdfs -o ./output -m ocr -l en
  $0 -i ./pdfs -o ./output -r -p 4 -f
EOF
    exit 0
}

# ---- 初始化环境 ----
setup_environment() {
    echo -e "${BLUE}===============================================${NC}"
    echo -e "${BLUE}  MinerU 环境初始化${NC}"
    echo -e "${BLUE}===============================================${NC}"

    # 1. 检查 Python 版本
    PYTHON=""
    for py in python3.12 python3.11 python3.10 python3.13; do
        if command -v "$py" &>/dev/null; then
            ver=$("$py" --version 2>&1 | grep -oE '[0-9]+\.[0-9]+')
            major=$(echo "$ver" | cut -d. -f1)
            minor=$(echo "$ver" | cut -d. -f2)
            if [[ "$major" -eq 3 && "$minor" -ge 10 && "$minor" -le 13 ]]; then
                PYTHON="$py"
                break
            fi
        fi
    done
    if [[ -z "$PYTHON" ]]; then
        echo -e "${RED}错误: 需要 Python 3.10-3.13。当前 Python 3.14+ 不受支持。${NC}"
        echo "建议: brew install python@3.12"
        exit 1
    fi
    echo -e "${GREEN}✓ Python:${NC} $PYTHON ($($PYTHON --version))"

    # 2. 创建虚拟环境
    if [[ ! -f "$VENV_PATH/bin/activate" ]]; then
        echo -e "${YELLOW}创建虚拟环境: ${VENV_PATH}${NC}"
        $PYTHON -m venv "$VENV_PATH"
    fi
    source "$VENV_PATH/bin/activate"
    echo -e "${GREEN}✓ 虚拟环境:${NC} $VENV_PATH"

    # 3. 安装 magic-pdf
    echo -e "${YELLOW}安装 magic-pdf ...${NC}"
    pip install -q magic-pdf opencv-python-headless openai ultralytics \
        doclayout-yolo rapid-table shapely pyclipper ftfy 2>&1 | tail -3
    echo -e "${GREEN}✓ magic-pdf 已安装${NC}"

    # 4. 创建配置文件
    if [[ ! -f "$CONFIG_FILE" ]]; then
        cat > "$CONFIG_FILE" << 'CONFEOF'
{
    "bucket_info": {"": ["", "", ""]},
    "models-dir": "MODELS_DIR_PLACEHOLDER",
    "device-mode": "cpu",
    "table-config": {"model": "rapid_table", "enable": true, "max_time": 400},
    "layout-config": {"model": "doclayout_yolo"},
    "formula-config": {"mfd_model": "yolo_v8_mfd", "mfr_model": "unimernet_small", "enable": true},
    "latex-delimiter-config": null,
    "llm-aided-config": null
}
CONFEOF
        # 替换 models-dir
        sed -i '' "s|MODELS_DIR_PLACEHOLDER|$MODELS_DIR|" "$CONFIG_FILE"
        echo -e "${GREEN}✓ 配置文件:${NC} $CONFIG_FILE"
    else
        echo -e "${GREEN}✓ 配置文件已存在:${NC} $CONFIG_FILE"
    fi

    # 5. 下载模型
    echo ""
    echo -e "${YELLOW}下载 MinerU 模型文件 (约 3.5GB，仅首次需要)...${NC}"
    echo -e "${CYAN}模型将保存到: ${MODELS_DIR}${NC}"

    if [[ -d "$MODELS_DIR/Layout" && -d "$MODELS_DIR/OCR" ]]; then
        echo -e "${GREEN}✓ 模型文件已存在，跳过下载。${NC}"
        echo "  如需重新下载，请删除: $MODELS_DIR"
    else
        python3 -c "
from modelscope import snapshot_download
import os, shutil

dest = os.path.expanduser('$MODELS_DIR')
os.makedirs(os.path.dirname(dest), exist_ok=True)

print('从 ModelScope 下载模型...')
model_dir = snapshot_download(
    '$MODELS_REPO',
    cache_dir=os.path.dirname(dest),
)
print(f'模型下载完成: {model_dir}')
" 2>&1 || {
            echo -e "${RED}模型下载失败。请手动执行:${NC}"
            echo "  source $VENV_PATH/bin/activate"
            echo "  python3 -c \"from modelscope import snapshot_download; snapshot_download('$MODELS_REPO', cache_dir='$HOME/.cache/mineru-models')\""
            exit 1
        }
        echo -e "${GREEN}✓ 模型下载完成${NC}"
    fi

    # 6. 修复 PyTorch 2.6+ 兼容性
    echo ""
    echo -e "${YELLOW}应用 PyTorch 兼容性补丁...${NC}"
    local patch_file="$VENV_PATH/lib/python3.12/site-packages/doclayout_yolo/nn/tasks.py"
    if [[ -f "$patch_file" ]] && grep -q 'ckpt = torch.load(file, map_location="cpu")' "$patch_file" 2>/dev/null; then
        sed -i '' 's/ckpt = torch.load(file, map_location="cpu")/ckpt = torch.load(file, map_location="cpu", weights_only=False)/' "$patch_file"
        echo -e "${GREEN}✓ 补丁已应用${NC}"
    else
        echo -e "${GREEN}✓ 无需补丁${NC}"
    fi

    # 7. 验证
    echo ""
    echo -e "${YELLOW}验证安装...${NC}"
    if magic-pdf --version &>/dev/null; then
        echo -e "${GREEN}✓ MinerU $(magic-pdf --version 2>&1) 初始化完成！${NC}"
    fi
    echo ""
    echo -e "${BLUE}===============================================${NC}"
    echo -e "${GREEN}  环境初始化完成！现在可以使用:${NC}"
    echo -e "  $0 -i <PDF目录> -o <输出目录>${NC}"
    echo -e "${BLUE}===============================================${NC}"
    exit 0
}

# ---- 参数解析 ----
while [[ $# -gt 0 ]]; do
    case $1 in
        --setup) setup_environment ;;
        -i|--input) INPUT_DIR="$2"; shift 2 ;;
        -o|--output) OUTPUT_DIR="$2"; shift 2 ;;
        -m|--method)
            case "$2" in auto|txt|ocr) METHOD="$2" ;; *)
                echo -e "${RED}错误: -m 仅支持 auto/txt/ocr${NC}"; exit 1 ;;
            esac; shift 2 ;;
        -l|--lang) LANG="$2"; shift 2 ;;
        -r|--recursive) RECURSIVE="true"; shift ;;
        -p|--parallel) PARALLEL="$2"; shift 2 ;;
        -f|--flatten) FLATTEN="true"; shift ;;
        -h|--help) usage ;;
        *) echo -e "${RED}未知参数: $1${NC}"; usage ;;
    esac
done

# ---- 参数校验 ----
[[ -z "$INPUT_DIR" ]] && { echo -e "${RED}错误: 请指定输入目录 (-i)${NC}"; usage; }
[[ -z "$OUTPUT_DIR" ]] && { echo -e "${RED}错误: 请指定输出目录 (-o)${NC}"; usage; }
[[ ! -d "$INPUT_DIR" ]] && { echo -e "${RED}错误: 输入目录不存在: ${INPUT_DIR}${NC}"; exit 1; }

# ---- 激活虚拟环境 ----
if [[ -f "$VENV_PATH/bin/activate" ]]; then
    source "$VENV_PATH/bin/activate"
else
    echo -e "${RED}错误: 虚拟环境不存在。请先运行: $0 --setup${NC}"
    exit 1
fi
command -v magic-pdf &>/dev/null || {
    echo -e "${RED}错误: magic-pdf 未安装。请先运行: $0 --setup${NC}"
    exit 1
}

# ---- 准备工作 ----
mkdir -p "$OUTPUT_DIR"
LOG_FILE="$OUTPUT_DIR/conversion_$(date +%Y%m%d_%H%M%S).log"
SUCCESS_COUNT=0; FAIL_COUNT=0
START_TIME=$(date +%s)

echo -e "${BLUE}===============================================${NC}"
echo -e "${BLUE}  PDF → MD 批量转换${NC}"
echo -e "${BLUE}===============================================${NC}"
echo -e "输入: ${GREEN}${INPUT_DIR}${NC}  →  输出: ${GREEN}${OUTPUT_DIR}${NC}"
echo -e "模式: ${GREEN}${METHOD}${NC}  并行: ${GREEN}${PARALLEL}${NC}  递归: ${GREEN}${RECURSIVE}${NC}"
echo -e "日志: ${GREEN}${LOG_FILE}${NC}"
echo -e "${BLUE}-----------------------------------------------${NC}"

echo "========== 转换日志 $(date '+%Y-%m-%d %H:%M:%S') ==========" >> "$LOG_FILE"

# ---- 收集文件 ----
collect_files() {
    local depth_flag=""
    [[ "$RECURSIVE" != "true" ]] && depth_flag="-maxdepth 1"
    find "$INPUT_DIR" $depth_flag -type f \( \
        -iname "*.pdf" -o -iname "*.ppt" -o -iname "*.pptx" \
        -o -iname "*.doc" -o -iname "*.docx" \
        -o -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \
    \) -print0 2>/dev/null
}

# ---- 转换单个文件 ----
convert_file() {
    local file="$1"
    local filename=$(basename "$file")
    local magic_args=(-p "$file" -o "$OUTPUT_DIR" -m "$METHOD")
    [[ -n "$LANG" ]] && magic_args+=(-l "$LANG")

    echo -e "${YELLOW}[处理]${NC} ${filename}"

    if magic-pdf "${magic_args[@]}" >> "$LOG_FILE" 2>&1; then
        local md_file=$(find "$OUTPUT_DIR" -name "${filename%.*}.md" -newer "$LOG_FILE" 2>/dev/null | head -1)
        if [[ -n "$md_file" ]]; then
            echo -e "  ${GREEN}✓ 成功${NC} → ${md_file#$OUTPUT_DIR/}"
        else
            echo -e "  ${GREEN}✓ 成功${NC}"
        fi
        return 0
    else
        echo -e "  ${RED}✗ 失败${NC}（详见日志）"
        return 1
    fi
}
export -f convert_file
export METHOD LANG OUTPUT_DIR LOG_FILE
export RED GREEN YELLOW NC

# ---- 处理 ----
if [[ "$PARALLEL" -eq 1 ]]; then
    while IFS= read -r -d '' file; do
        if convert_file "$file"; then
            ((SUCCESS_COUNT++)) || true
        else
            ((FAIL_COUNT++)) || true
        fi
    done < <(collect_files)
else
    TEMP_DIR=$(mktemp -d)
    trap "rm -rf $TEMP_DIR" EXIT
    while IFS= read -r -d '' file; do echo "$file"; done < <(collect_files) > "$TEMP_DIR/filelist.txt"
    cat "$TEMP_DIR/filelist.txt" | xargs -P "$PARALLEL" -I {} bash -c '
        convert_file "$1" && echo "OK" >> "'"$TEMP_DIR"'/results.txt" || echo "FAIL" >> "'"$TEMP_DIR"'/results.txt"
    ' _ {}
    SUCCESS_COUNT=$(grep -c "OK" "$TEMP_DIR/results.txt" 2>/dev/null || echo 0)
    FAIL_COUNT=$(grep -c "FAIL" "$TEMP_DIR/results.txt" 2>/dev/null || echo 0)
fi

# ---- 展平输出 ----
if [[ "$FLATTEN" == "true" ]]; then
    echo -e "\n${CYAN}展平输出目录...${NC}"
    find "$OUTPUT_DIR" -name "*.md" ! -name "README.md" | while read -r md; do
        base=$(basename "$md")
        target="$OUTPUT_DIR/$base"
        if [[ "$md" != "$target" ]]; then
            cp "$md" "$target" 2>/dev/null && echo -e "  ${GREEN}→${NC} $base" || true
        fi
    done
fi

# ---- 汇总 ----
END_TIME=$(date +%s)
echo ""
echo -e "${BLUE}===============================================${NC}"
echo -e "  转换完成: ${GREEN}${SUCCESS_COUNT} 成功${NC} / ${RED}${FAIL_COUNT} 失败${NC}"
echo -e "  耗时: $((END_TIME - START_TIME)) 秒"
echo -e "  输出: ${OUTPUT_DIR}"
echo -e "${BLUE}===============================================${NC}"

exit 0
