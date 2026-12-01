# 回覆中文檢查 hook（zh-reply-check）

Claude Code 的 Stop hook：每一輪結束時檢查 Claude 給使用者看的文字，如果以英文為主就擋下，要求用繁體中文重寫。判定方式寫在 `zh_reply_check.py` 開頭的說明。

這個資料夾沒有 `SKILL.md`，不是技能，只是借 skills repo 同步到每台電腦。

## 換電腦安裝

1. 先 `git pull` 這個 repo。
2. 在 PowerShell 執行：

   ```powershell
   powershell -ExecutionPolicy Bypass -File "$HOME\.claude\skills\_hooks\zh-reply-check\install.ps1"
   ```

3. 開新的 Claude Code 對話才會生效。

需求：`python` 要在 PATH 上。腳本會用該台電腦自己的家目錄組出路徑，不寫死任何使用者名稱。

## 改了檢查規則之後

改這裡的 `zh_reply_check.py`，commit/push；各台電腦 pull 後重跑一次 `install.ps1`（會覆蓋 `~/.claude/hooks/zh_reply_check.py`，設定檔已註冊過就不會動）。
