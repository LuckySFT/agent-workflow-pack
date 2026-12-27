#requires -Version 5.1
<#
.SYNOPSIS
  檢查 .ps1 是否踩到本機已知的四個陷阱。
.DESCRIPTION
  用法：pwsh -NoProfile -File check-ps1.ps1 -Path <腳本.ps1>
  離開碼：0 = 全過；1 = 有問題（逐項列出行號）
  檢查項目皆為實測確認過的行為，不是風格建議。
#>
param(
    [Parameter(Mandatory)][string]$Path
)

if (-not (Test-Path -LiteralPath $Path)) {
    Write-Error "找不到檔案：$Path"
    exit 64
}

$problems = @()
$bytes = [System.IO.File]::ReadAllBytes($Path)
$lines = [System.IO.File]::ReadAllLines($Path)

# --- 檢查 1：BOM ---------------------------------------------------------
# 無 BOM 時 Windows PowerShell 5.1 會用系統 ANSI 碼頁（本機為 950）解碼，
# 中文變亂碼；且奇數個中文字會吞掉下一個位元組（若落在 0x40-0x7E）。
$hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
$hasNonAscii = $false
foreach ($b in $bytes) { if ($b -gt 0x7F) { $hasNonAscii = $true; break } }

if ($hasNonAscii -and -not $hasBom) {
    $problems += [pscustomobject]@{
        Line = 1
        Level = 'ERROR'
        Msg  = '檔案含非 ASCII 字元但沒有 UTF-8 BOM，5.1 執行會亂碼'
        Fix  = '[System.IO.File]::WriteAllText($p, $text, (New-Object System.Text.UTF8Encoding $true))'
    }
} elseif (-not $hasNonAscii -and -not $hasBom) {
    Write-Host "  (純 ASCII 檔，無 BOM 可接受)" -ForegroundColor DarkGray
}

# --- 檢查 2：反引號換行後有尾隨空白 --------------------------------------
# 反引號後只要多一個空白，換行就不會被跳脫，後續行會被當成獨立指令，
# 錯誤訊息是難以聯想的 "The term 'X' is not recognized"。
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '`[ \t]+$') {
        $problems += [pscustomobject]@{
            Line = $i + 1
            Level = 'ERROR'
            Msg  = '反引號後面有尾隨空白，換行跳脫會失效'
            Fix  = '刪掉反引號後的空白，或改用陣列 + splatting（@args）'
        }
    }
}

# --- 檢查 3：呼叫外部程式後沒檢查 $LASTEXITCODE --------------------------
# $ErrorActionPreference = "Stop" 對原生程式的非零離開碼無效（5.1 與 7.x 皆然）。
$nativePattern = '(?<![\w-])(npx|npm|node|git|gh|clasp|firebase|cmd|iconv|python|pip|dotnet|curl|robocopy|xcopy)(\.exe)?\s'
for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    if ($line -match '^\s*#') { continue }
    if ($line -match $nativePattern) {
        # 往後看 5 行內有沒有檢查離開碼
        $window = $lines[$i..([Math]::Min($i + 5, $lines.Count - 1))] -join "`n"
        if ($window -notmatch '\$LASTEXITCODE') {
            $problems += [pscustomobject]@{
                Line = $i + 1
                Level = 'WARN'
                Msg  = "呼叫外部程式後 5 行內未檢查 `$LASTEXITCODE：$($line.Trim())"
                Fix  = 'if ($LASTEXITCODE -ne 0) { throw "指令失敗 ($LASTEXITCODE)" }'
            }
        }
    }
}

# --- 檢查 4：管線中用 Select-Object -First 裁切 --------------------------
# 會發出 StopUpstreamCommands，直接砍掉上游行程（實測：上游只跑 2/5 次）。
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*#') { continue }
    if ($lines[$i] -match '\|\s*Select-Object\s+-First' -or $lines[$i] -match '\|\s*select\s+-First') {
        $problems += [pscustomobject]@{
            Line = $i + 1
            Level = 'WARN'
            Msg  = 'Select-Object -First 會中止上游行程，長時間執行的外部程式會被砍掉'
            Fix  = '先 `... *> out.txt` 落地再讀檔，不要在同一管線裁切'
        }
    }
}

# --- 輸出 ----------------------------------------------------------------
if ($problems.Count -eq 0) {
    Write-Host "✓ 四項檢查全部通過（$($lines.Count) 行）" -ForegroundColor Green
    exit 0
}

foreach ($p in $problems | Sort-Object Line) {
    $color = if ($p.Level -eq 'ERROR') { 'Red' } else { 'Yellow' }
    Write-Host ("{0} 第 {1} 行：{2}" -f $p.Level, $p.Line, $p.Msg) -ForegroundColor $color
    Write-Host ("        修法：{0}" -f $p.Fix) -ForegroundColor DarkGray
}

$errCount = @($problems | Where-Object Level -eq 'ERROR').Count
Write-Host ""
Write-Host "共 $($problems.Count) 項（ERROR $errCount）" -ForegroundColor Cyan
exit 1
