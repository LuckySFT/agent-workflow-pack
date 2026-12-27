# 安裝步驟（給 AI agent 執行）

> 你（AI agent）正在幫使用者安裝「跨 agent 工作流」。照下面步驟逐一執行，每一步都要實際跑指令看結果，
> 不要假設環境正常，不要跳過檢查。Claude Code 用 `AskUserQuestion` 問問題；其他 agent 用文字列出選項。

## 這個懶人包會幫你做什麼

- 在 `~/.claude/CLAUDE.md` 加一段全域工作規則（原有內容保留，加在標記區塊內）
- 安裝 4 個 skill 到 `~/.claude/skills/`：`project-init`（建專案三檔）、`startup`（開工）、
  `shutdown`（收工）、`writing-for-agents`（寫給 agent 看的文件）
- 有用 Codex 的話，在 `~/.codex/AGENTS.md` 加一段指路，讓 Codex 讀同一份規則與 skill
- 可選三組（使用者選才裝）：
  - rules（`-Rules`）：`~/.claude/rules/` 的 `code-review`、`debugging`、`documentation`
  - 子 agent（`-Agents`）：`~/.claude/agents/` 的 `scout`、`reviewer`、`web-reader`，加上 `~/.claude/rules/subagents.md`；會連 rules 一起裝
  - 通用 skill（`-Skills`）：`ps1-authoring`、`big5-edit`

## 步驟零：環境檢查

逐項執行，結果記下來，最後放進回報：

1. `git --version` → 沒有就停下來，請使用者安裝 Git（`winget install --id Git.Git -e`），裝好重開終端機再繼續
2. `powershell -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'` → 確認能執行 Windows PowerShell
   （要用單引號，雙引號會讓外層 shell 先展開 `$`）
3. `claude --version` → 記下有沒有 Claude Code
4. `codex --version`，以及家目錄下有沒有 `.codex` 資料夾 → 記下有沒有 Codex
5. 在 Git Bash 執行 `iconv --version` → 記下結果。只影響 `big5-edit`：沒有 iconv 時它會改走 PowerShell 路線，不擋安裝

Claude Code 與 Codex 都沒有 → 停下來告訴使用者：本工作流需要至少其中一個。

## 步驟一：取得 repo

repo 已經在本機（使用者給的是本機路徑，或你已在 repo 目錄內）→ 跳過這步。否則：

```powershell
git clone <使用者給的 repo 網址> "$env:TEMP\agent-workflow-pack"
```

- 目錄已存在 → 先 `git -C "$env:TEMP\agent-workflow-pack" pull` 更新，不要重新 clone
- clone 失敗 → 把錯誤訊息給使用者看（多半是網路或公司 proxy 擋住 github.com），**不要嘗試其他取得方式**

以下 `<repo>` 代表 repo 目錄。

## 步驟二：預演並給使用者確認

1. 問使用者：要不要一併設定 Codex？（步驟零偵測到 Codex 才問；沒偵測到就不加 `-Codex`）
2. 問使用者要裝哪些可選組別（可複選，全部不選也可以）：rules（`-Rules`）、子 agent（`-Agents`）、通用 skill（`-Skills`）。
   子 agent 只有 Claude Code 用得到；選了子 agent 會連 rules 一起裝，先講清楚。以下 `[選項]` 代表 `-Codex` 與選到的組別
3. 預演：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<repo>\install.ps1" -DryRun [選項]
   ```

4. 離開碼非 0 → 預檢沒過，什麼都沒寫。把 `[失敗]` 行給使用者看，依原因處理後重跑預演：
   - 「編碼不是 UTF-8」：問使用者同意後，用下面的指令轉檔（會先另存 `.bak`）。**不要用你自己的讀檔／寫檔工具轉**，
     那會用錯編碼讀而弄壞中文。偵測到 `UTF-16` 時把 `950` 換成 `'Unicode'`：

     ```powershell
     powershell -NoProfile -Command '$p = Join-Path $HOME ".claude\CLAUDE.md"; Copy-Item $p "$p.bak"; $t = [IO.File]::ReadAllText($p, [Text.Encoding]::GetEncoding(950)); [IO.File]::WriteAllText($p, $t, (New-Object Text.UTF8Encoding $false))'
     ```

     （目標是 Codex 的檔就把 `.claude\CLAUDE.md` 換成 `.codex\AGENTS.md`）轉完給使用者看前幾行，確認中文正常再重跑預演
   - 「標記不完整或重複」：把那幾行給使用者看，請使用者決定保留哪一組，或全部刪掉
   - 「無法寫入」：請使用者關掉開著該檔的程式，或取消唯讀屬性
   - 「設定了環境變數 CLAUDE_CONFIG_DIR／CODEX_HOME」：停下來，告訴使用者本包只支援預設位置
   - 「目標已存在但類型不同」：使用者在該位置放了同名的資料夾或檔案，給使用者看路徑，請使用者自己改名或移走
5. 把預演輸出原樣給使用者看，特別指出：
   - `[取代]`：使用者原本就有同名的 skill、rule 或 agent，安裝會取代它（原本的會備份）
   - `[附加]`：使用者原本就有 CLAUDE.md／AGENTS.md，會在檔尾加一段，原內容不動
6. **使用者同意才進步驟三。**

## 步驟三：安裝

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<repo>\install.ps1" [選項]
```

- 看離開碼：0 才算成功。非 0 → 把 `[失敗]` 那幾行給使用者看，不要說「完成」
- Claude Code 若因為「修改自身設定」擋下這個指令，請使用者在提示列輸入下面這行自己執行
  （`!` 開頭會在目前的 session 裡執行）：
  `! powershell -NoProfile -ExecutionPolicy Bypass -File "<repo>\install.ps1" [選項]`

## 步驟四：回報與驗收

用這個格式回報：

```
✅/❌ Git：<版本>
✅/❌ Claude Code：<版本或未安裝>
✅/❌/— Codex：<版本或未安裝；有沒有設定指路>
✅/❌ 安裝：<install.ps1 離開碼與 [驗收] 行數>
➕ 可選組別：<裝了哪些｜無>
📦 備份：<輸出中的備份路徑，沒有就寫「無（全新安裝）」>
```

接著告訴使用者驗收方式：

1. **關掉並重開** Claude Code／Codex（規則和 skill 只在啟動時載入）
2. 在新目錄說「初始化專案」→ 應該先問四個問題，回答後建出 `AGENTS.md`、`CLAUDE.md`、`handoff.md`
3. 說「收工」→ 應該重寫 `handoff.md`，並在 commit 前給你看訊息
4. 重開後說「開工」→ 應該讀 `handoff.md` 報告上次做到哪，然後等你選方向
5. 有裝子 agent：在 Claude Code 輸入 `/agents` → 清單裡應該有 `scout`、`reviewer`、`web-reader`

## 如果安裝失敗，如何重來

- **重跑安裝是安全的**：相同的檔案會顯示 `[相同]` 並略過；標記區塊會被取代，不會重複附加。
  但使用者改過的 skill、rule、agent 與區塊內容會被**蓋回原版**（原本的會備份）
- **安裝中途失敗**：輸出最後會印備份路徑，改動前的檔案都在那裡；修好原因後重跑即可
- **完整移除**：

  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File "<repo>\install.ps1" -Uninstall
  ```

  會移除兩個檔的標記區塊（不論當初有沒有加 `-Codex`），以及內容和本包一致的 skill、rule、agent（不論當初選了哪些組別）。
  使用者改過或自己寫的同名項目顯示 `[保留]`，不會刪。
  安裝時被 `[取代]` 的舊項目 **不會自動放回**，要從備份目錄手動複製回去
- **備份位置**：`~/.claude/backups/agent-workflow-pack-<時間>/`，每次安裝或移除都會多一份
