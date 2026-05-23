#!/usr/bin/env bash
set -euo pipefail

IN_MD="${1:-}"
OUT_PDF="${2:-}"

if [ -z "${IN_MD}" ] || [ -z "${OUT_PDF}" ]; then
  echo "用法：md_to_pdf_with_mermaid.sh <输入md路径> <输出pdf路径>"
  exit 2
fi

if [ ! -f "${IN_MD}" ]; then
  echo "输入文件不存在：${IN_MD}"
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
CSS_FILE="${SKILL_DIR}/assets/pdf_print_style.css"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

MD_CLEAN="${TMP_DIR}/clean.md"
MD_IMG="${TMP_DIR}/with_images.md"
IMG_DIR="${TMP_DIR}/mermaid_images"
HTML="${TMP_DIR}/out.html"

mkdir -p "${IMG_DIR}"

# 0) 依赖检查
python3 - <<'PY'
import sys
missing = []
try:
    import requests  # noqa
except Exception:
    missing.append("requests")
if missing:
    print("缺少依赖：", ",".join(missing))
    sys.exit(1)
PY

# 1) 清理 YAML front matter（避免导出 PDF 时把元信息当正文打印）
python3 - "${IN_MD}" "${MD_CLEAN}" <<'PY'
import re, sys, pathlib
src, dst = sys.argv[1], sys.argv[2]
text = pathlib.Path(src).read_text(encoding="utf-8")
if text.lstrip().startswith("---"):
    text = re.sub(r"\A---\s*\r?\n[\s\S]*?\r?\n---\s*\r?\n", "", text, count=1)
pathlib.Path(dst).write_text(text, encoding="utf-8")
print("已输出清理版 MD：", dst)
PY

# 2) Mermaid 渲染为图片，并替换代码块
python3 - "${MD_CLEAN}" "${IMG_DIR}" "${MD_IMG}" <<'PY'
import base64, json, os, re, sys, pathlib, requests, zlib, time

in_md, img_dir, out_md = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3]
img_dir.mkdir(parents=True, exist_ok=True)
text = pathlib.Path(in_md).read_text(encoding="utf-8")

blocks = re.findall(r"```mermaid\s*\n([\s\S]*?)\n```", text)
if not blocks:
    # 没有 mermaid 代码块，直接原样输出
    pathlib.Path(out_md).write_text(text, encoding="utf-8")
    print("未发现 mermaid 代码块，直接输出：", out_md)
    raise SystemExit(0)

def encode_pako(mermaid_text: str) -> str:
    code = mermaid_text.strip() + "\n"
    payload = {
        "code": code,
        "mermaid": json.dumps({"theme": "default"}, ensure_ascii=False, indent=2),
        "updateEditor": True,
        "autoSync": True,
        "updateDiagram": True,
    }
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    comp = zlib.compress(raw, 9)
    b64 = base64.urlsafe_b64encode(comp).decode("ascii").rstrip("=")
    return "pako:" + b64

paths = []
for i, code in enumerate(blocks, 1):
    token = encode_pako(code)
    url = f"https://mermaid.ink/img/{token}?bgColor=white"
    last_err = None
    for attempt in range(3):
        try:
            r = requests.get(url, timeout=120)
            r.raise_for_status()
            break
        except Exception as e:
            last_err = e
            time.sleep(1.5 * (attempt + 1))
    else:
        raise last_err

    out_path = img_dir / f"mmd_{i:02d}.jpg"
    out_path.write_bytes(r.content)
    paths.append(out_path)

idx = 0
def repl(_m):
    global idx
    idx += 1
    p = paths[idx - 1]
    rel = os.path.relpath(p, start=pathlib.Path(out_md).parent)
    # 强制图片独立成段，避免被渲染成“行内图片”导致高度被压扁
    return f"\n\n![流程图{idx}]({rel})\n\n"

out = re.sub(r"```mermaid\s*\n[\s\S]*?\n```", repl, text)
pathlib.Path(out_md).write_text(out, encoding="utf-8")
print(f"已渲染并替换 {idx} 个 mermaid 代码块为图片引用。输出：{out_md}")
PY

# 3) Markdown -> HTML
pandoc "${MD_IMG}" \
  --from=gfm \
  --to=html5 \
  --standalone \
  --css "${CSS_FILE}" \
  -o "${HTML}"

# 4) HTML -> PDF（weasyprint）
python3 - "${HTML}" "${OUT_PDF}" <<'PY'
import os, sys
from weasyprint import HTML

html_path, out_pdf = sys.argv[1], sys.argv[2]
base_url = os.path.dirname(os.path.abspath(html_path))
HTML(html_path, base_url=base_url).write_pdf(out_pdf)
print("已导出 PDF：", out_pdf)
PY

echo "完成：${OUT_PDF}"

