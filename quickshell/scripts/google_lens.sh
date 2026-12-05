#!/usr/bin/env bash
set -euo pipefail

SRC="${1:-/tmp/qs-shot-lens.png}"
if [[ ! -f "$SRC" ]]; then
    notify-send -u normal "Google Lens" "Файл скриншота не найден"
    exit 1
fi

HTML="/tmp/qs-lens-submit.html"
python3 - "$SRC" "$HTML" <<PYEOF
import sys, base64, time

src, out_html = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    b64 = base64.b64encode(f.read()).decode("ascii")

ts = str(int(time.time() * 1000))
tpl = (
    "<!doctype html>\n"
    "<html><head><meta charset=\"utf-8\"><title>Google Lens</title></head>\n"
    "<body style=\"background:#1e2326;color:#d3c6aa;font-family:sans-serif;display:flex;align-items:center;justify-content:center;height:100vh;margin:0\">\n"
    "<p>Отправка изображения в Google Lens...</p>\n"
    "<form id=\"f\" action=\"https://lens.google.com/v3/upload?stcs=__TS__\" method=\"POST\" enctype=\"multipart/form-data\">\n"
    "  <input type=\"file\" name=\"encoded_image\" id=\"i\" style=\"display:none\">\n"
    "</form>\n"
    "<script>\n"
    "  const b64 = \"__B64__\";\n"
    "  const bin = atob(b64);\n"
    "  const arr = new Uint8Array(bin.length);\n"
    "  for (let i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);\n"
    "  const file = new File([arr], \"screenshot.png\", {type: \"image/png\"});\n"
    "  const dt = new DataTransfer();\n"
    "  dt.items.add(file);\n"
    "  document.getElementById(\"i\").files = dt.files;\n"
    "  document.getElementById(\"f\").submit();\n"
    "</script>\n"
    "</body></html>\n"
)

with open(out_html, "w") as f:
    f.write(tpl.replace("__TS__", ts).replace("__B64__", b64))
PYEOF

nohup xdg-open "$HTML" >/dev/null 2>&1 &
