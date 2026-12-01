<#
安裝「Claude Code 中文回覆檢查」Stop hook（單檔、可重複執行）。

用法（在要安裝的電腦上，用一般 PowerShell 執行）：
    powershell -ExecutionPolicy Bypass -File .\安裝中文回覆檢查hook.ps1

做的事：
  1. 找到可用的 Python（依序試 python、py、python3），記下 python.exe 的完整路徑
  2. 把檢查程式寫到 <ClaudeDir>\hooks\zh_reply_check.py
  3. 備份 <ClaudeDir>\settings.json，只新增／更新 hooks.Stop 裡這一筆，其他設定不動（重複執行不會重複加）
  4. 自我測試：英文要被擋、中文要放行、已擋過一次不再擋
移除：刪掉 settings.json 裡 hooks.Stop 中 args 含 zh_reply_check.py 的那一筆，再刪掉 hooks\zh_reply_check.py。
#>
param([string]$ClaudeDir = (Join-Path $env:USERPROFILE ".claude"))
$ErrorActionPreference = "Stop"

# 1) 找 Python
$py = $null
foreach ($cand in @("python", "py", "python3")) {
    if (-not (Get-Command $cand -ErrorAction SilentlyContinue)) { continue }
    try {
        $out = & $cand -c "import sys; print(sys.executable if sys.version_info >= (3, 6) else '')" 2>$null
        if ($LASTEXITCODE -eq 0 -and $out -and (Test-Path ([string]$out).Trim())) { $py = ([string]$out).Trim(); break }
    } catch { }
}
if (-not $py) { Write-Host "找不到可用的 Python 3（試過 python、py、python3）。請先安裝 Python 再執行。" -ForegroundColor Red; exit 1 }
Write-Host "Python：$py"

# 2) 寫入檢查程式（UTF-8 無 BOM）
$hooksDir = Join-Path $ClaudeDir "hooks"
New-Item -ItemType Directory -Force -Path $hooksDir | Out-Null
$hookPath = Join-Path $hooksDir "zh_reply_check.py"
$utf8 = New-Object System.Text.UTF8Encoding($false)
$hookCode = @'
"""Stop hook：檢查這一輪 Claude 給使用者看的文字是否以英文為主；是就擋下要求改用繁體中文。
範圍＝最後一則使用者訊息之後、所有 assistant 的 text 區塊（含工具呼叫之間的短訊息）。
判定：去掉程式碼區塊、行內 `code`、網址、路徑後，英文單字 >= 12 且 中文字數 < 英文單字數 → 以英文為主。
stop_hook_active（已被擋過一次）時不再擋，避免無限迴圈。任何錯誤一律放行（exit 0）。"""
import json, re, sys

def english_heavy(text):
    t = re.sub(r"```.*?```", " ", text, flags=re.S)
    t = re.sub(r"`[^`]*`", " ", t)
    t = re.sub(r"https?://\S+|[A-Za-z]:[\\/]\S*|(?:\.{0,2}/)?(?:[\w.-]+/)+[\w.-]+", " ", t)
    cjk = len(re.findall(r"[\u4e00-\u9fff]", t))
    words = len(re.findall(r"[A-Za-z]{2,}", t))
    return words >= 12 and cjk < words, cjk, words

def turn_texts(path):
    rows = [json.loads(l) for l in open(path, encoding="utf-8") if l.strip()]
    out = []
    for r in reversed(rows):
        msg = r.get("message") or {}
        c = msg.get("content")
        if r.get("type") == "user":
            is_tool_result = isinstance(c, list) and any(isinstance(b, dict) and b.get("type") == "tool_result" for b in c)
            if not is_tool_result and not r.get("isMeta"):
                break
        elif r.get("type") == "assistant" and isinstance(c, list):
            out += [b.get("text", "") for b in c if isinstance(b, dict) and b.get("type") == "text"]
    return out

def main():
    data = json.load(sys.stdin)
    if data.get("stop_hook_active"):
        return
    bad = [t for t in turn_texts(data["transcript_path"]) if english_heavy(t)[0]]
    if bad:
        print(json.dumps({"decision": "block", "reason":
            "這一輪有給使用者看的文字以英文為主（開頭：「" + bad[0].strip()[:60].replace("\n", " ") + "…」）。"
            "使用者規範要求一律用繁體中文回覆。請把這一輪的回覆內容用繁體中文完整重寫一次（不要只道歉）。"}))  # 預設 ensure_ascii=True：純 ASCII 輸出，避開 Windows cp950 亂碼

if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass

'@
[IO.File]::WriteAllText($hookPath, $hookCode, $utf8)
Write-Host "檢查程式：$hookPath"

# 3)+4) 合併設定與自我測試交給 Python（JSON 處理比 PowerShell 5.1 可靠）
$installer = @'
import json, os, shutil, subprocess, sys, tempfile, time
settings, hook, py = sys.argv[1:4]
hook_f, py_f = hook.replace("\\", "/"), py.replace("\\", "/")
d = {}
if os.path.exists(settings):
    raw = open(settings, encoding="utf-8-sig").read()
    try:
        d = json.loads(raw) if raw.strip() else {}
    except ValueError as e:
        print("settings.json 不是合法 JSON，未做任何修改：", e); sys.exit(2)
    bak = settings + ".bak_" + time.strftime("%Y%m%d_%H%M%S")
    shutil.copy2(settings, bak); print("已備份原設定：" + bak)
entry = {"type": "command", "command": py_f, "args": [hook_f], "timeout": 15}
stop = d.setdefault("hooks", {}).setdefault("Stop", [])
found = False
for g in stop:
    hs = g.get("hooks", [])
    for i, h in enumerate(hs):
        if "zh_reply_check.py" in h.get("command", "") + " ".join(h.get("args", [])):
            if not found: hs[i] = entry
            found = True
    g["hooks"] = [h for h in hs if h is entry or "zh_reply_check.py" not in h.get("command", "") + " ".join(h.get("args", []))]
stop[:] = [g for g in stop if g.get("hooks")]
if not found: stop.append({"hooks": [entry]})
with open(settings, "w", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(d, ensure_ascii=False, indent=2) + "\n")
print(("已更新" if found else "已新增") + " hooks.Stop 設定：" + settings)

def run(rows, active=False):
    fd, tp = tempfile.mkstemp(suffix=".jsonl"); os.close(fd)
    open(tp, "w", encoding="utf-8").write("\n".join(json.dumps(r, ensure_ascii=False) for r in rows))
    p = subprocess.run([py, hook], input=json.dumps({"transcript_path": tp, "stop_hook_active": active}).encode(), capture_output=True, timeout=30)
    os.remove(tp); return p.stdout.decode("utf-8", "replace").strip()
u = {"type": "user", "message": {"content": "測試"}}
en = {"type": "assistant", "message": {"content": [{"type": "text", "text": "The benchmark is still running. I will continue analysing it once it finishes and then clean everything up."}]}}
zh = {"type": "assistant", "message": {"content": [{"type": "text", "text": "測速還在背景執行，跑完會比對 log 再刪掉暫存資料夾 C:\Workspace\repos\test\run.log。"}]}}
ok = True
try:
    r = run([u, en]); ok &= json.loads(r).get("decision") == "block"
except Exception: ok = False
ok &= run([u, zh]) == "" and run([u, en], active=True) == ""
print("自我測試：" + ("通過" if ok else "失敗"))
sys.exit(0 if ok else 3)
'@
$tmp = Join-Path $env:TEMP ("zh_hook_install_" + [guid]::NewGuid().ToString("N") + ".py")
[IO.File]::WriteAllText($tmp, $installer, $utf8)
try {
    $env:PYTHONIOENCODING = "utf-8"
    & $py $tmp (Join-Path $ClaudeDir "settings.json") $hookPath $py
    $code = $LASTEXITCODE
} finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
if ($code -ne 0) { Write-Host "安裝未完成（代碼 $code），請看上面訊息。" -ForegroundColor Red; exit $code }
Write-Host "完成。新開的 Claude Code 對話就會生效（已開著的對話通常也會自動重新載入）。" -ForegroundColor Green
