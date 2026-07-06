# 一鍵在 Windows 跑 forwarder.py demo（不依賴 Termux）
# 用法：
#   cd C:\Users\RS540\tablet-loan-system\docs\rfid-forwarder
#   先確認 .env 已建好 + 填好值
#   再跑：powershell -ExecutionPolicy Bypass -File run-on-windows.ps1

$ErrorActionPreference = 'Stop'

$envFile = Join-Path $PSScriptRoot ".env"
if (-not (Test-Path $envFile)) {
    Write-Host "ERROR: 找不到 .env 檔" -ForegroundColor Red
    Write-Host "請先：cp .env.example .env，然後填入 READER_HOST/UID/SECRET" -ForegroundColor Yellow
    exit 1
}

Write-Host "Loading .env..." -ForegroundColor Cyan
Get-Content $envFile | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '=' } | ForEach-Object {
    $parts = $_ -split '=', 2
    $key = $parts[0].Trim()
    $val = $parts[1].Trim().Trim('"').Trim("'")
    [Environment]::SetEnvironmentVariable($key, $val, 'Process')
    Write-Host "  $key=$($val.Substring(0, [Math]::Min(40, $val.Length)))..." -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "Starting forwarder.py..." -ForegroundColor Green
Write-Host "Press Ctrl+C to stop." -ForegroundColor Yellow
Write-Host ""

python (Join-Path $PSScriptRoot "forwarder.py")
