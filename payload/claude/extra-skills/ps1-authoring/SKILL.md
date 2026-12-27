---
name: ps1-authoring
description: 寫出在 Windows PowerShell 5.1 與 PowerShell 7 都能正確執行的 .ps1 腳本。當使用者說「寫一個 PowerShell 腳本」「寫個 ps1」「做一支自動化腳本」「用 PowerShell 幫我」「這個腳本跑不動」「PowerShell 亂碼」「腳本明明成功卻沒做事」「參數不見了」時，請一定要使用此技能。產出或修改任何 .ps1 檔案前也一定要先載入。本技能涵蓋實測確認過的陷阱：UTF-8 BOM、外部程式離開碼、管線裁切砍掉上游、反引號換行、$PSScriptRoot 為空、參數內嵌雙引號被吃掉，並附自動檢查腳本。不適用於一次性的互動式指令（那直接執行即可）。
---

# 寫 .ps1 腳本

本機的 ANSI 碼頁是 **950（Big5）**，且 5.1 與 7 兩個版本並存。
以下陷阱都**實測驗證過**，共同特徵是：**腳本不會報錯，只是安靜地做錯事**。

---

## 步驟零：環境檢查

```powershell
$PSVersionTable.PSVersion                                    # 目前 host 版本
(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage').ACP   # 本機為 950
Test-Path "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"     # 5.1 是否存在
```

**關鍵認知：你無法控制別人用哪個版本執行你的腳本。**
排程工作、右鍵「用 PowerShell 執行」、舊系統的呼叫，很多仍是 5.1。
因此一律以「5.1 也要能跑」為標準。

---

## 陷阱一 🔴 含中文的 .ps1 必須存成帶 BOM 的 UTF-8

### 實測結果

| 執行環境 | 無 BOM | 有 BOM |
| --- | --- | --- |
| Windows PowerShell 5.1 | `OK: 銝剜?皜祈岫閮` ← 亂碼 | `OK: 中文測試訊息` ✅ |
| PowerShell 7.x | `OK: 中文測試訊息` ✅ | ✅ |

5.1 對無 BOM 檔案改用系統 ANSI 碼頁（本機 950）解碼。

### 更危險的是「吞字元」，不是亂碼

一個中文字是 3 個 UTF-8 位元組。cp950 兩位元組一組，
所以**奇數個連續中文字會留下一個懸空的前導位元組，吃掉後面那個位元組**——
條件是該位元組落在 `0x40–0x7E`（含反引號、`}`、`{`、`|`、英文字母）。

實測：`Write-Output "完`tOK"`（1 個中文字 + 反引號跳脫）

```
無 BOM: 輸出=[摰?OK]   含真正的 Tab? False   ← 反引號被吞，跳脫失效
有 BOM: 輸出=[完	OK]   含真正的 Tab? True    ← 正確
```

**腳本照跑、沒有錯誤訊息，只是行為錯了。**
（`'` `"` `$` `(` 不在 `0x40–0x7E`，解碼器會自行復原，所以多數情況只是亂碼不是語法錯誤。）

### 🔴 怎麼正確寫出 BOM：`-Encoding UTF8` 在兩個版本意思相反

實測同一段程式碼在兩版本產生的檔頭：

| 寫法 | 5.1 產出 | 7.x 產出 |
| --- | --- | --- |
| `Set-Content -Encoding UTF8` | **有 BOM** | **無 BOM** ⚠️ |
| `Out-File -Encoding UTF8` | **有 BOM** | **無 BOM** ⚠️ |
| `[System.IO.File]::WriteAllText(..., (New-Object System.Text.UTF8Encoding $true))` | 有 BOM | 有 BOM ✅ |

**這是最容易中的一條**：在 PowerShell 7 裡用 `Set-Content -Encoding UTF8` 寫出 .ps1，
得到的是無 BOM 檔，拿到 5.1 就壞。

**一律用這行寫檔，不要用 cmdlet 的 `-Encoding UTF8`：**

```powershell
[System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding $true))
```

> 用 Write／Edit 工具建立的 .ps1 **預設沒有 BOM**，寫完必須補上（見上行）。
> 7.x 的 `-Encoding utf8BOM` 也可以，但 5.1 不認得這個值，跨版本不安全。

讀檔同理：`Get-Content` 讀 UTF-8 檔要明確加 `-Encoding UTF8`。

---

## 陷阱二 🔴 `$ErrorActionPreference = "Stop"` 對外部程式無效

### 實測結果（兩個版本都一樣）

```
5.1: 繼續執行了 LASTEXITCODE=3
7.x: 繼續執行了 LASTEXITCODE=3
```

`$ErrorActionPreference` 只管 PowerShell 自己的錯誤，
**原生程式（npx / git / clasp / cmd / python…）回非零離開碼時腳本會若無其事繼續跑**，
最後印出「完成」。

### 正確寫法

```powershell
npx some-command
if ($LASTEXITCODE -ne 0) { throw "npx 失敗（離開碼 $LASTEXITCODE）" }
```

> PowerShell 7.3+ 有 `$PSNativeCommandUseErrorActionPreference` 可改變此行為，
> 但**本機實測為 `False`**，且 5.1 完全沒有這個變數。
> **不要依賴它，一律自己檢查。**

### 反方向：5.1 會把 stderr 當成終止錯誤

實測（2026-11-05，5.1）：`$ErrorActionPreference = "Stop"` 下執行 `& python -m pip install ... *>> $log`，
pip 安裝成功、離開碼 0，只是往 stderr 寫了一行 PATH 警告 → 5.1 把它包成 `NativeCommandError` **中止整支腳本**，
後面的環境全沒跑到。觸發條件是 stderr 有被重導向（`2>`、`2>&1`、`*>`、`*>>`）。7.2 以後不會。

呼叫期間改回 `Continue`，成敗只看離開碼：

```powershell
$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try { & $exe @exeArgs *>> $log } finally { $ErrorActionPreference = $prevEap }
if ($LASTEXITCODE -ne 0) { throw "$exe 失敗（離開碼 $LASTEXITCODE）" }
```

---

## 陷阱三 🟡 管線接 `Select-Object -First N` 會砍掉上游

### 實測結果

```
有裁切：上游實際跑了 2 次（應為 5）
無裁切：上游實際跑了 5 次
```

`Select-Object -First N` 湊滿數量後會發出 `StopUpstreamCommands`，**直接中止上游**。

用它取長時間執行的外部程式的前幾行輸出時，那支程式會被**中途殺掉**，
`$LASTEXITCODE` 為空，看起來像程式自己壞了。

### 正確寫法

```powershell
# ❌ 會把 someTool 殺掉
someTool.exe | Select-Object -First 10

# ✅ 先落地再讀檔
someTool.exe *> "$env:TEMP\out.txt"
if ($LASTEXITCODE -ne 0) { throw "someTool 失敗（$LASTEXITCODE）" }
Get-Content "$env:TEMP\out.txt" -TotalCount 10
```

---

## 陷阱四 🟡 反引號換行：問題不是反引號，是後面的空白

### 實測結果

| 寫法 | 結果 |
| --- | --- |
| 反引號後直接換行 | `[A B C]` ✅ 正常（5.1 與 7 皆然） |
| **反引號後多一個空白** | `A B` + `The term 'B' is not recognized...` ❌ |
| 陣列 + splatting | `[A B C]` ✅ |

反引號後只要多一個**看不見的空白**，換行就不被跳脫，
後續行被當成獨立指令，錯誤訊息完全聯想不到原因。

### 建議寫法：陣列 + splatting

```powershell
$npxArgs = @('-y', 'some-package', '--flag', $value)
npx @npxArgs
if ($LASTEXITCODE -ne 0) { throw "npx 失敗（$LASTEXITCODE）" }
```

參數用陣列管理，**沒有換行跳脫問題，也方便條件式增減參數**。

---

## 陷阱五 ⚪ `$PSScriptRoot` 只在以檔案執行時有值

實測：`pwsh -Command '...'` 下 `$PSScriptRoot` 為**空字串**。

貼進主控台執行、或用 `-Command` 執行時都拿不到值。
腳本若要定位自身目錄，先判斷：

```powershell
$root = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
```

---

## 陷阱六 🟡 5.1 傳給外部程式的參數，內嵌的雙引號會被吃掉

實測（2026-11-10，正式主機上的 5.1）：

```powershell
& $py @('-c', 'c = cfg(); print(c["redirect_uri"])')
# Python 實際收到：print(c[redirect_uri])  → NameError: name 'redirect_uri' is not defined
```

5.1 組命令列時不會替參數裡的 `"` 加跳脫，接收端（Python、多數 C 程式）照 Windows 規則解析，把它當成引號拿掉。
**單引號 PowerShell 字串、陣列＋splatting 都擋不住**。7.3 以後預設改了（`$PSNativeCommandArgumentPassing`），5.1 沒有這個設定。

更糟的是引號沒成對時，**後面的參數會被併成同一個**（本機實測，Python 印 `sys.argv[1:]`）：

| 傳入 `@('a"b', 'a\"b')` | 收到 |
| --- | --- |
| 5.1 | `['ab a"b']` ← 兩個參數併成一個 |
| 7.x | `['a"b', 'a\\"b']` |

正確寫法（擇一）：

- 傳給外部程式的程式碼片段**不要有雙引號**：Python 改用單引號（PowerShell 單引號字串裡寫 `''` 代表一個 `'`），或乾脆改寫成不需要字串的寫法。
- 程式碼長一點就寫成檔案（`.py`）再執行，不要塞進 `-c`。
- 真的要傳雙引號：寫成 `\"`（5.1 專用；7.3 以後會變成多一個反斜線，跨版本要先判斷版本）。

---

## 寫完一定要跑檢查

```powershell
powershell -NoProfile -File ~/.claude/skills/ps1-authoring/scripts/check-ps1.ps1 -Path <腳本.ps1>
```

| 離開碼 | 意義 |
| --- | --- |
| 0 | 四項全過 |
| 1 | 逐項列出行號、問題與修法（ERROR 必修，WARN 要確認是否刻意） |

檢查項目：BOM、反引號尾隨空白、外部程式未檢查 `$LASTEXITCODE`、管線裁切。

---

## 不該做的事

- ❌ **用 `Set-Content` / `Out-File` 的 `-Encoding UTF8` 寫 .ps1** — 7.x 產出無 BOM
- ❌ 用 Write／Edit 工具寫完 .ps1 就交件 — 那樣沒有 BOM，**要補**
- ❌ 呼叫外部程式後不檢查 `$LASTEXITCODE`
- ❌ 依賴 `$PSNativeCommandUseErrorActionPreference`（5.1 沒有，本機實測為 False）
- ❌ 在同一管線用 `Select-Object -First N` 裁切外部程式輸出
- ❌ 反引號後留空白
- ❌ 假設腳本一定用 PowerShell 7 執行
- ❌ 只在 7.x 測過就當作完成 — **含中文的腳本一定要用 5.1 實測一次**

---

## 回報格式

```
腳本：<路徑>
目標版本：5.1 + 7.x 皆可
BOM：✓ 有（efbbbf）
check-ps1.ps1：✓ 四項通過 ／ ✗ 第 N 行 <問題>
5.1 實測：✓ 通過（含中文輸出正確）
外部程式離開碼檢查：✓ N 處皆有 ／ ✗ 第 N 行缺
```

含中文的腳本**沒有在 5.1 實測過就不算完成**：

```powershell
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -File <腳本.ps1>
```

---

## 如果腳本壞了，怎麼判斷

| 症狀 | 原因 |
| --- | --- |
| 中文變亂碼 | 無 BOM，且用 5.1 執行 |
| 跳脫字元（`` `t `` `` `n ``）失效、行為怪異但不報錯 | 無 BOM 導致奇數中文字吞掉反引號 |
| 印出「完成」但實際沒做事 | 外部程式失敗了卻沒檢查 `$LASTEXITCODE` |
| 5.1 下外部程式明明成功，腳本卻以 `NativeCommandError` 中止 | Stop 模式＋stderr 重導向，stderr 的警告被當錯誤（陷阱二「反方向」） |
| 外部程式跑到一半被砍、`$LASTEXITCODE` 是空的 | 管線裡有 `Select-Object -First N` |
| `The term 'X' is not recognized` 但 X 明明是參數 | 反引號後有尾隨空白 |
| 找不到相對路徑的檔案 | `$PSScriptRoot` 在該執行方式下為空 |
| 傳給 `python -c` 等的程式碼在 5.1 報 NameError／語法錯誤，7.x 正常 | 參數內嵌的雙引號被 5.1 吃掉（陷阱六） |
