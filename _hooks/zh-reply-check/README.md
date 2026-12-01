# 回覆中文檢查 hook（zh-reply-check）

Claude Code 的 Stop hook：每一輪結束時檢查 Claude 給使用者看的文字，如果以英文為主就擋下，要求用繁體中文重寫。

這個資料夾沒有 `SKILL.md`，不是技能，只是借 skills repo 同步到每台電腦。

## 換電腦安裝

1. 先 `git pull` 這個 repo。
2. 在 PowerShell 執行：

   ```powershell
   powershell -ExecutionPolicy Bypass -File "$HOME\.claude\skills\_hooks\zh-reply-check\安裝中文回覆檢查hook.ps1"
   ```

3. 開新的 Claude Code 對話才會生效。

`安裝中文回覆檢查hook.ps1` 是單一檔案，檢查程式就內嵌在裡面。它會：

- 自己找 Python（依序試 python、py、python3）。
- 寫出 `~/.claude/hooks/zh_reply_check.py`。
- 備份 `settings.json`，只新增或更新 `hooks.Stop` 裡這一筆。
- 跑自我測試。

重複執行也安全，不會重複加。路徑依該台電腦的家目錄與 Python 位置產生。移除方式寫在腳本開頭的說明裡。

## 改檢查規則

改腳本裡 `$hookCode` 那段，commit 並 push；各台電腦 pull 後重跑一次安裝腳本。
