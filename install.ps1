<#
.SYNOPSIS
  安裝／移除跨 agent 工作流（全域 CLAUDE.md 段落、4 個 skill、Codex 指路段落），以及可選的 rules、子 agent、通用 skill。
.DESCRIPTION
  - 先預檢（編碼、標記、可寫入），任何一項不過就什麼都不寫、離開碼 1。
  - skill／rule／agent：複製到 <家目錄>\.claude\ 底下。已存在且內容不同 → 先備份再取代；相同 → 略過。
  - CLAUDE.md／Codex AGENTS.md：原有文字一個字元都不改，只新增或更新標記區塊。
  - 移除：一律涵蓋所有可選元件，只刪「內容和本包一致」的項目（同名但不同的保留），檔案只拿掉標記區塊。
  - 改動前的檔案備份到 <家目錄>\.claude\backups\agent-workflow-pack-<時間>\。
  - 寫完逐項驗收，不一致即離開碼 1。
.PARAMETER HomeDir
  家目錄，預設為目前使用者的家目錄。測試時指向假目錄。
.PARAMETER Codex
  一併寫入 <家目錄>\.codex\AGENTS.md 的指路段落。
.PARAMETER Rules
  一併安裝 rules（code-review、debugging、documentation）到 <家目錄>\.claude\rules\。
.PARAMETER Agents
  一併安裝子 agent（scout、reviewer、web-reader）與子 agent 使用規則。reviewer 要讀 code-review rule，所以會連 -Rules 一起裝。
.PARAMETER Skills
  一併安裝通用 skill（ps1-authoring、big5-edit）。
.PARAMETER All
  等於 -Rules -Agents -Skills。
.PARAMETER DryRun
  只預檢並列出會做的事，不寫入。
.PARAMETER Uninstall
  移除標記區塊與本包的 skill、rule、agent，不論當初選了哪些組別（移除前一樣先備份）。
#>
[CmdletBinding()]
param(
    [string]$HomeDir = [Environment]::GetFolderPath('UserProfile'),
    [switch]$Codex,
    [switch]$Rules,
    [switch]$Agents,
    [switch]$Skills,
    [switch]$All,
    [switch]$DryRun,
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$Begin = '<!-- agent-workflow-pack:begin -->'
$End = '<!-- agent-workflow-pack:end -->'
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$Utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
$Utf8Bom = New-Object System.Text.UTF8Encoding $true
$script:failed = $false
$script:backupUsed = $false

function Write-Line([string]$tag, [string]$msg) { Write-Output ("[{0}] {1}" -f $tag, $msg) }
function Fail([string]$msg) { Write-Line '失敗' $msg; $script:failed = $true }

# ---------- 檔案與雜湊 ----------

function Get-FileSha([string]$path) {
    # 不用 Get-FileHash：從 pwsh 啟動 5.1 時模組路徑被污染，會找不到它
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($path))) }
    finally { $sha.Dispose() }
}

# 目錄：相對路徑 → 雜湊；單檔：只有一筆 '.'
function Get-ItemHashes([string]$path) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $path)) { return $map }
    if (Test-Path -LiteralPath $path -PathType Leaf) { $map['.'] = Get-FileSha $path; return $map }
    $base = (Resolve-Path -LiteralPath $path).Path.TrimEnd('\')
    Get-ChildItem -LiteralPath $path -Recurse -File -Force | ForEach-Object {
        $map[$_.FullName.Substring($base.Length + 1)] = Get-FileSha $_.FullName
    }
    return $map
}

function Test-SameItem([string]$a, [string]$b) {
    $ha = Get-ItemHashes $a
    $hb = Get-ItemHashes $b
    if ($ha.Count -ne $hb.Count) { return $false }
    foreach ($k in $ha.Keys) { if ($hb[$k] -ne $ha[$k]) { return $false } }
    return $true
}

# 能不能以寫入模式開啟（唯讀屬性、被其他程式鎖住都會失敗）
# 共用模式開檔：防毒、索引程式短暫開著剛寫好的檔案是常態，用獨占模式會誤判。重試 3 次
function Test-Writable([string]$path) {
    for ($i = 0; $i -lt 3; $i++) {
        try {
            $fs = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            $fs.Close(); return $true
        } catch { Start-Sleep -Milliseconds 300 }
    }
    return $false
}

# 讀 UTF-8 文字檔；非 UTF-8 回傳 $null 與原因
function Read-TextFile([string]$path) {
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes.Length -ge 2 -and (($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF))) {
        return @{ Error = 'UTF-16' }
    }
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $offset = 0
    if ($hasBom) { $offset = 3 }
    try { $text = $Utf8Strict.GetString($bytes, $offset, $bytes.Length - $offset) }
    catch { return @{ Error = 'Big5／CP950 或其他非 UTF-8 編碼' } }
    $nl = "`n"
    if ($text.Contains("`r`n")) { $nl = "`r`n" }
    return @{ Text = $text; Bom = $hasBom; NL = $nl; Error = $null }
}

function Write-TextFile([string]$path, [string]$text, [bool]$bom) {
    $enc = $Utf8NoBom
    if ($bom) { $enc = $Utf8Bom }
    $parent = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($path, $text, $enc)
}

# 切成行，每行保留自己的換行字元，接回去與原文逐字相同
function Split-Lines([string]$text) {
    $arr = @([regex]::Split($text, '(?<=\n)') | Where-Object { $_.Length -gt 0 })
    return ,$arr
}
# 連行尾空白、tab 一起去掉：標記行尾多一個空白也要認得，否則重跑會再附加一個區塊
function Get-Bare([string]$line) { return $line.TrimEnd([char[]]" `t`r`n") }

# 標記必須各自獨占一行，而且「沒有」或「恰好一組 begin 在 end 之前」
function Find-Block($lines) {
    $b = @(); $e = @()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $bare = Get-Bare $lines[$i]
        if ($bare -eq $Begin) { $b += $i }
        elseif ($bare -eq $End) { $e += $i }
    }
    if ($b.Count -eq 0 -and $e.Count -eq 0) { return @{ Found = $false; Error = $null } }
    if ($b.Count -eq 1 -and $e.Count -eq 1 -and $b[0] -lt $e[0]) { return @{ Found = $true; B = $b[0]; E = $e[0]; Error = $null } }
    return @{ Error = "標記不完整或重複（begin $($b.Count) 個、end $($e.Count) 個），請手動整理成恰好一組或全部刪掉" }
}

# 環境變數若只是指向預設位置（Codex 執行子行程時可能帶著）就不算衝突
function Test-SamePath([string]$a, [string]$b) {
    try { return ([IO.Path]::GetFullPath($a).TrimEnd('\', '/') -ieq [IO.Path]::GetFullPath($b).TrimEnd('\', '/')) }
    catch { return $false }
}

function Join-Range($lines, [int]$from, [int]$to) {
    if ($from -gt $to) { return '' }
    return -join $lines[$from..$to]
}

function Backup-Item([string]$path, [string]$relName) {
    $dest = Join-Path $backupDir $relName
    $parent = Split-Path -Parent $dest
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Copy-Item -LiteralPath $path -Destination $dest -Recurse -Force
    $script:backupUsed = $true
}

# 整個目錄搬進備份：同磁碟改名要嘛整個成功、要嘛完全不動，不會留下刪一半的 skill
function Move-ToBackup([string]$path, [string]$relName) {
    $dest = Join-Path $backupDir $relName
    $parent = Split-Path -Parent $dest
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        [IO.File]::Move($path, $dest)
    } elseif ([IO.Path]::GetPathRoot($path) -ieq [IO.Path]::GetPathRoot($dest)) {
        # 被鎖住時會丟例外、目錄原封不動，由外層 catch 回報
        [IO.Directory]::Move($path, $dest)
    } else {
        Copy-Item -LiteralPath $path -Destination $dest -Recurse -Force
        Remove-Item -LiteralPath $path -Recurse -Force
    }
    $script:backupUsed = $true
}

# ---------- 區塊：計算新內容（不寫入） ----------

# 回傳 @{ Action; Text }，Action 為 新增／附加／更新／相同／移除／略過
function Get-BlockPlan([string]$target, [string]$sourceFile, $f) {
    $src = (Read-TextFile $sourceFile).Text.TrimEnd()
    if ($Uninstall) {
        if ($null -eq $f) { return @{ Action = '略過'; Note = '不存在' } }
        $lines = Split-Lines $f.Text
        $blk = Find-Block $lines
        if (-not $blk.Found) { return @{ Action = '略過'; Note = '沒有本工作流的區塊' } }
        $from = $blk.B
        # 安裝時在區塊前加了一個空行，一併拿掉
        if ($from -gt 0 -and (Get-Bare $lines[$from - 1]).Length -eq 0) { $from-- }
        $text = (Join-Range $lines 0 ($from - 1)) + (Join-Range $lines ($blk.E + 1) ($lines.Count - 1))
        return @{ Action = '移除'; Text = $text }
    }
    if ($null -eq $f) {
        return @{ Action = '新增'; Text = $Begin + "`n" + $src + "`n" + $End + "`n"; Bom = $false }
    }
    $nl = $f.NL
    $inner = ($src -replace "\r?\n", $nl) + $nl
    $lines = Split-Lines $f.Text
    $blk = Find-Block $lines
    if ($blk.Found) {
        $text = (Join-Range $lines 0 $blk.B) + $inner + (Join-Range $lines $blk.E ($lines.Count - 1))
        if ($text -ceq $f.Text) { return @{ Action = '相同' } }
        return @{ Action = '更新'; Text = $text }
    }
    # 原文一個字元都不動，只在後面接：（補齊換行）＋空行＋區塊
    $sep = ''
    if ($f.Text.Length -gt 0) {
        if (-not $f.Text.EndsWith("`n")) { $sep = $nl }
        $sep += $nl
    }
    return @{ Action = '附加'; Text = $f.Text + $sep + $Begin + $nl + $inner + $End + $nl }
}

# ---------- 主流程 ----------

$mode = '安裝'
if ($Uninstall) { $mode = '移除' }
if ($DryRun) { $mode += '（預演，不寫入）' }

try {
    $root = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
    $payload = Join-Path $root 'payload'
    if (-not (Test-Path -LiteralPath $payload)) { throw "找不到 payload 目錄：$payload（請在 repo 根目錄執行）" }
    if (-not (Test-Path -LiteralPath $HomeDir)) { throw "家目錄不存在：$HomeDir" }

    $claudeDir = Join-Path $HomeDir '.claude'
    $backupDir = Join-Path $claudeDir ("backups\agent-workflow-pack-" + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $doCodex = ($Codex -or $Uninstall)
    if ($All) { $Rules = $true; $Agents = $true; $Skills = $true }
    $rulesImplied = ($Agents -and -not $Rules -and -not $Uninstall)
    if ($Agents) { $Rules = $true }

    # 安裝項目：Kind = skill／rule／agent；移除時涵蓋全部可選元件
    $items = @()
    function Add-Items([string]$srcRel, [string]$dstRel, [string]$kind) {
        $srcRoot = Join-Path $payload $srcRel
        Get-ChildItem -LiteralPath $srcRoot -Force | Sort-Object Name | ForEach-Object {
            $script:items += @{ Label = "$kind $($_.Name)"; Kind = $kind; Src = $_.FullName; Dst = (Join-Path $claudeDir "$dstRel\$($_.Name)"); Rel = "$dstRel\$($_.Name)" }
        }
    }
    Add-Items 'claude\skills' 'skills' 'skill'
    if ($Rules -or $Uninstall) { Add-Items 'claude\rules' 'rules' 'rule' }
    if ($Agents -or $Uninstall) { Add-Items 'claude\agents' 'agents' 'agent'; Add-Items 'claude\rules-agents' 'rules' 'rule' }
    if ($Skills -or $Uninstall) { Add-Items 'claude\extra-skills' 'skills' 'skill' }

    $targets = @(@{ Label = '~/.claude/CLAUDE.md'; Path = (Join-Path $claudeDir 'CLAUDE.md'); Src = (Join-Path $payload 'claude\CLAUDE.md'); Backup = 'CLAUDE.md' })
    if ($doCodex) {
        $targets += @{ Label = '~/.codex/AGENTS.md'; Path = (Join-Path $HomeDir '.codex\AGENTS.md'); Src = (Join-Path $payload 'codex\AGENTS.md'); Backup = 'codex-AGENTS.md' }
    }

    Write-Output "== agent-workflow-pack $mode =="
    Write-Output "家目錄：$HomeDir"
    if ($rulesImplied) { Write-Line '說明' '-Agents 會連 -Rules 一起裝（reviewer 要讀 code-review rule）' }

    # ----- 1. 預檢：任何一項不過就什麼都不寫 -----
    if (-not $PSBoundParameters.ContainsKey('HomeDir')) {
        if ($env:CLAUDE_CONFIG_DIR -and -not (Test-SamePath $env:CLAUDE_CONFIG_DIR $claudeDir)) { Fail "設定了環境變數 CLAUDE_CONFIG_DIR=$($env:CLAUDE_CONFIG_DIR)，Claude Code 不讀 ~/.claude，請先和使用者確認要裝到哪裡" }
        if ($doCodex -and $env:CODEX_HOME -and -not (Test-SamePath $env:CODEX_HOME (Join-Path $HomeDir '.codex'))) { Fail "設定了環境變數 CODEX_HOME=$($env:CODEX_HOME)，Codex 不讀 ~/.codex，請先和使用者確認要裝到哪裡" }
    }

    foreach ($it in $items) {
        # 上層（例如 ~/.claude/rules）是一個檔案時，寫入會在執行到一半才失敗、留下半套安裝
        $parent = Split-Path -Parent $it.Dst
        if (-not $Uninstall -and (Test-Path -LiteralPath $parent -PathType Leaf)) { Fail "$($it.Label)：$parent 應該是資料夾，但現在是一個檔案，請手動處理"; continue }
        if (-not (Test-Path -LiteralPath $it.Dst)) {
            if ($Uninstall) { $it.Plan = '略過' } else { $it.Plan = '新增' }
            continue
        }
        $srcIsFile = Test-Path -LiteralPath $it.Src -PathType Leaf
        $dstIsFile = Test-Path -LiteralPath $it.Dst -PathType Leaf
        if ($srcIsFile -ne $dstIsFile) {
            # 移除時：類型不同就不可能是本包裝的，保留即可，不擋其他部分
            if ($Uninstall) { $it.Plan = '保留'; continue }
            Fail "$($it.Label)：目標已存在但類型不同（檔案／資料夾），請手動處理：$($it.Dst)"; continue
        }
        $same = Test-SameItem $it.Src $it.Dst
        if ($Uninstall) { if ($same) { $it.Plan = '移除' } else { $it.Plan = '保留' } }
        else { if ($same) { $it.Plan = '相同' } else { $it.Plan = '取代' } }
        if ($it.Plan -eq '取代' -or $it.Plan -eq '移除') {
            Get-ChildItem -LiteralPath $it.Dst -Recurse -File -Force | ForEach-Object {
                if (-not (Test-Writable $_.FullName)) { Fail "$($it.Label) 無法寫入（唯讀或被其他程式開著）：$($_.FullName)" }
            }
        }
    }

    foreach ($t in $targets) {
        $t.File = $null
        if (Test-Path -LiteralPath $t.Path) {
            $f = Read-TextFile $t.Path
            if ($f.Error) {
                # 移除時：非 UTF-8 的檔不可能是本包寫的區塊，略過即可，不擋其他部分
                if ($Uninstall) { $t.Plan = @{ Action = '略過'; Note = "編碼不是 UTF-8（$($f.Error)），不含本包區塊" }; continue }
                Fail "$($t.Label) 的編碼不是 UTF-8（偵測到：$($f.Error)），為了不弄壞內容，請先把它轉成 UTF-8 再重跑"; continue
            }
            $blk = Find-Block (Split-Lines $f.Text)
            if ($blk.Error) { Fail "$($t.Label)：$($blk.Error)"; continue }
            $t.File = $f
        }
        $t.Plan = Get-BlockPlan $t.Path $t.Src $t.File
        if ($t.File -and $t.Plan.Action -ne '相同' -and $t.Plan.Action -ne '略過' -and -not (Test-Writable $t.Path)) {
            Fail "$($t.Label) 無法寫入（唯讀或被其他程式開著）"
        }
    }

    if ($script:failed) { Write-Output "== 預檢未通過，沒有寫入任何檔案 =="; exit 1 }

    # ----- 2. 列出計畫 -----
    foreach ($it in $items) {
        switch ($it.Plan) {
            '取代' { Write-Line '取代' "$($it.Label)（原本的會先備份）" }
            '保留' { Write-Line '保留' "$($it.Label)（內容和本包不同，可能是使用者自己的，不刪）" }
            '略過' { Write-Line '略過' "$($it.Label) 不存在" }
            default { Write-Line $it.Plan $it.Label }
        }
    }
    foreach ($t in $targets) {
        $note = ''
        switch ($t.Plan.Action) {
            '附加' { $note = '（原內容不動，加在檔尾，原檔會先備份）' }
            '更新' { $note = '（只換標記區塊內的內容，原檔會先備份）' }
            '移除' { $note = '（只拿掉標記區塊，原檔會先備份）' }
            '略過' { $note = "（$($t.Plan.Note)）" }
        }
        Write-Line $t.Plan.Action "$($t.Label)$note"
    }
    if ($DryRun) { Write-Output '== 預演結束，未寫入任何檔案 =='; exit 0 }

    # ----- 3. 執行 -----
    foreach ($it in $items) {
        $act = $it.Plan
        if ($act -eq '取代' -or $act -eq '移除') {
            Move-ToBackup $it.Dst $it.Rel
        }
        if ($act -eq '新增' -or $act -eq '取代') {
            New-Item -ItemType Directory -Path (Split-Path -Parent $it.Dst) -Force | Out-Null
            Copy-Item -LiteralPath $it.Src -Destination $it.Dst -Recurse -Force
        }
    }
    foreach ($t in $targets) {
        $act = $t.Plan.Action
        if ($act -eq '相同' -or $act -eq '略過') { continue }
        if ($t.File) { Backup-Item $t.Path $t.Backup; $bom = $t.File.Bom } else { $bom = $false }
        Write-TextFile $t.Path $t.Plan.Text $bom
    }

    # ----- 4. 驗收 -----
    foreach ($it in $items) {
        if ($Uninstall) {
            if ($it.Plan -eq '移除' -and (Test-Path -LiteralPath $it.Dst)) { Fail "$($it.Label) 仍存在" }
        } elseif (Test-SameItem $it.Src $it.Dst) { Write-Line '驗收' "$($it.Label) 雜湊一致" }
        else { Fail "$($it.Label) 雜湊不一致" }
    }
    foreach ($t in $targets) {
        if ($t.Plan.Action -eq '略過') { continue }
        $f = Read-TextFile $t.Path
        $blk = Find-Block (Split-Lines $f.Text)
        if ($Uninstall) {
            if ($blk.Found -or $blk.Error) { Fail "$($t.Label) 的區塊沒有移除乾淨" } else { Write-Line '驗收' "$($t.Label) 已無工作流區塊" }
            continue
        }
        $expected = ((Read-TextFile $t.Src).Text -replace "\r\n", "`n").TrimEnd()
        $lines = Split-Lines $f.Text
        if ($blk.Found) { $inner = ((Join-Range $lines ($blk.B + 1) ($blk.E - 1)) -replace "\r\n", "`n").TrimEnd() } else { $inner = $null }
        if ($inner -ceq $expected) { Write-Line '驗收' "$($t.Label) 區塊內容一致" } else { Fail "$($t.Label) 區塊內容與安裝來源不一致" }
    }
} catch {
    Fail "執行中斷：$($_.Exception.Message)"
}

if ($script:backupUsed) { Write-Output "備份：$backupDir" }
if ($script:failed) { Write-Output "== $mode 未完成，見上方 [失敗]；改動前的檔案在上面的備份目錄 =="; exit 1 }
Write-Output "== $mode 完成 =="
exit 0
