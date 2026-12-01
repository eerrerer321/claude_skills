# 安裝「回覆要用繁體中文」的 Stop hook（換電腦 pull 之後跑一次即可，重複跑也安全）
# 1. 把 zh_reply_check.py 複製到 ~/.claude/hooks/
# 2. 在 ~/.claude/settings.json 註冊 Stop hook（已註冊就跳過；有改才備份原檔）
# 用法：powershell -ExecutionPolicy Bypass -File "$HOME\.claude\skills\_hooks\zh-reply-check\install.ps1"
$ErrorActionPreference = 'Stop'
if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw '找不到 python：這個 hook 要用 python 執行，請先確認 python 在 PATH 上'
}
$claudeDir = Join-Path $HOME '.claude'
$hooksDir = Join-Path $claudeDir 'hooks'
$settings = Join-Path $claudeDir 'settings.json'
$dst = Join-Path $hooksDir 'zh_reply_check.py'

New-Item -ItemType Directory -Force $hooksDir | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'zh_reply_check.py') $dst -Force
Write-Host "已複製：$dst"

$dstForward = $dst.Replace([char]92, [char]47)   # 反斜線換成正斜線，和現有設定寫法一致
python (Join-Path $PSScriptRoot 'register_hook.py') $settings $dstForward
if ($LASTEXITCODE -ne 0) { throw '註冊 hook 失敗，請看上面的錯誤訊息' }
Write-Host '完成。新開的 Claude Code 對話才會套用。'
