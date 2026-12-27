---
name: project-init
description: 專案初始化。當使用者說「初始化專案」「開新專案」「建立專案藍圖」「補建 AGENTS.md」「這個專案還沒設定」時，請一定要使用此技能。本技能會建立跨 agent 通用的 AGENTS.md（專案藍圖）、CLAUDE.md（只放 @AGENTS.md 導入與 Claude 專屬項）、handoff.md（交接檔），並視情況 git init。不適用於已經有 AGENTS.md 的專案（那該用 startup 開工）。
---

# 專案初始化

建立三個檔，讓**任何 agent、任何時間**都能接手這個專案。

> **為什麼藍圖叫 `AGENTS.md` 而不是 `CLAUDE.md`**：
> AGENTS.md 是跨 agent 開放格式，Codex／Gemini CLI／OpenCode 都讀得懂。
> Claude Code 只讀 CLAUDE.md，所以用 `@AGENTS.md` 導入。
> 這樣哪天換 Codex 接手不用重寫任何東西——**這是刻意的保險設計**。

---

## 步驟零：環境檢查

1. `pwd` 確認目錄。**專案名 = 這層目錄名**。
2. **已有 `AGENTS.md` 或 `handoff.md`？→ 停下來問使用者是否覆蓋。** 不要直接蓋。
3. 掃描現有檔案，了解這是什麼專案（有沒有 `.git`、什麼語言、有沒有既有 CLAUDE.md）。
   既有 CLAUDE.md 有專案知識 → 搬進 AGENTS.md，CLAUDE.md 只留導入與 Claude 專屬項；
   搬之前把計畫給使用者確認。
4. `git --version` → 沒有 git 就跳過 L2，回報註明。

檢查完直接進入 L1 的提問，**不要先建檔**。

---

## L1：專案藍圖與交接檔（永遠執行）

### 🛑 停止點：先問使用者四件事，收到回答前不得建立任何檔案

> 這一步常被跳過——模型看到每項都有退路（用目錄名、留白），就判定「不問也能完成」直接建檔。
> **退路只在使用者回答「暫不決定」時才用，不是不問的理由。**

一次問完（Claude Code 用 `AskUserQuestion`；其他 agent 用文字一次列出四題與選項）：

| 題目 | 選項 |
|---|---|
| 專案名稱（只用在 `AGENTS.md` 標題） | `用目錄名 <目錄名>`／`暫不決定` |
| 一句話目標 | `我口述，你整理成一句`／`暫不決定` |
| 關鍵時程 | `沒有固定時程`／`暫不決定` |
| 未來是否部署到其他機器 | `不部署（只在本機使用）`／`會部署（目標機待定）`／`暫不決定` |

目標的規則：照抄或整理使用者說的話；**AI 自己編目的是禁止的**。
選「我口述」→ 等使用者說完，整理成一句後給使用者確認再寫入。

「暫不決定」一律寫 `待定`，讓下一個 agent 知道這是還沒決定，而不是漏寫。

### 1. 建 `AGENTS.md`

```markdown
# <專案名稱>

> 跨 agent 通用的專案藍圖。任何 agent 的每個 session 都應先讀本檔 ＋ `handoff.md`。

## 這個專案要解決什麼
> 本節只有使用者能改。agent 不得為了配合實作或交差而改寫、縮小或補填；
> 覺得目標該調整，提出來問使用者。

<一句話；沒有就留白>

## 關鍵時程
<沒有就留白>

## 目標與路線圖
- [ ] 階段一：
- [ ] 階段二：

## 架構與慣例
<技術棧、資料流、命名慣例。掃描結果自動帶入，之後手動維護>

## 驗收方式
<怎樣算做完：測試指令、要看到什麼輸出>

## 部署
<不部署：「僅在本機使用，不部署。」／會部署：「會部署（目標機待定）。開發機路徑不等於部署機路徑，寫死路徑前先確認目標機的實際路徑。」／待定>

## 禁止事項
- 憑證、API key、明文連線帳密絕不寫入產出物或 commit
- <專案特有的>

## 工作約定
- 任何 agent：**開工先讀 `handoff.md`，收工必更新 `handoff.md`**
- 修改共用檔案前先讀最新內容，避免覆蓋其他 agent 的變更
- 所有回應與文件使用繁體中文
```

「這個專案要解決什麼」底下那段引言要原樣保留，**不能寫成 HTML 註解**（理由同下方 CLAUDE.md：
agent 看不到）。它用來擋「為了做完工作而改掉目標」。

**資料夾結構、檔案清單不要寫進去**——讀檔即得，而且會 drift。

### 2. 建 `CLAUDE.md`（只放導入與 Claude 專屬）

```markdown
@AGENTS.md

## Claude Code 專屬

> ⚠️ 專案知識一律寫進 `AGENTS.md`，不要加在本檔。
> 本檔只放 Claude Code 專屬機制（skill 名稱、plan mode、rules 指向）。
> 同樣的內容不要在兩個檔各寫一份——會各自演化，而且分岔時沒有任何警告。
```

⚠️ **`@AGENTS.md` 不能包在反引號或程式碼區塊裡**，否則不會被當成 import。
⚠️ **那段擋板要用一般文字（引言區塊），不能寫成 HTML 註解**——
block-level HTML 註解會在注入 context 前被移除，agent 看不到。
⚠️ import 只是組織整理，**不會省 context**——AGENTS.md 一樣在啟動時載入。

### 3. 建 `handoff.md`

用 `shutdown` skill 定義的格式，「目前做到哪」填「專案初始化完成」，更新者填 agent 名與時間。

---

## L2：本機 git

已經是 git repo → 跳過 `git init`，只補 `.gitignore` 缺的項目。

```bash
git init
```

`git config user.name` 或 `user.email` 沒有值（全域與本 repo 都沒有）→ 問使用者要填什麼，不要自己編。

`.gitignore` 至少要有：

```gitignore
.venv/
node_modules/
.env
*.key
credentials.*
.notes/
.claude/
```

把三個檔與 `.gitignore` 做初始 commit。**只做本機 git，不建遠端 repo、不 push。**

---

## 回報格式

```
🏗️ <專案名> 初始化完成
✅ L1：AGENTS.md、CLAUDE.md（@AGENTS.md）、handoff.md
📦 部署：<不部署／會部署（目標機待定）／待定>
✅ L2：git init + 初始 commit（<短 hash>）／⚠️ 沒有 git，未做
```

最後提醒使用者：
- `AGENTS.md` 的目的若留白，請使用者之後自己補。
- 任何寫成 `待定` 的項目都列出來。

---

## 不該做的事

- ❌ 沒問 L1 那四題就建檔（退路只給「暫不決定」用）
- ❌ 未經確認就覆蓋既有 `AGENTS.md`／`handoff.md`／`CLAUDE.md`
- ❌ 建遠端 repo 或 push
- ❌ 把資料夾結構、檔案清單寫進 AGENTS.md（會 drift）
- ❌ 由 AI 自己編「這個專案要解決什麼」或關鍵時程
- ❌ 把 `@AGENTS.md` 寫在程式碼區塊裡（不會觸發 import）

---

## 之後的日常

交給搭檔技能：**開工 `startup` 讀、收工 `shutdown` 寫。**
