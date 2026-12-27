# 跨 agent 工作流（指路）

> 本段只指路，不放規則內容。正本在 Claude Code 的設定目錄，改規則請改正本。

## 每個 session 開始前先讀
- `~/.claude/CLAUDE.md`（Windows：`%USERPROFILE%\.claude\CLAUDE.md`）：全域規則
- `~/.claude/rules/` 底下的每個 `.md`（有這個資料夾才讀）：審查、除錯、文件等規則

正本與本段衝突時以正本為準。

## skill
正本提到「載入 `X` skill」或「用 `X` skill」時，讀 `~/.claude/skills/X/SKILL.md` 並照做。
使用者說以下的話時，同樣去讀對應的 SKILL.md：

| 使用者說 | 讀 |
|---|---|
| 開工、我們繼續、上次做到哪 | `startup` |
| 收工、下班、先到這裡、記錄一下進度 | `shutdown` |
| 初始化專案、開新專案、補建 AGENTS.md | `project-init` |
| 要寫或改 skill、AGENTS.md、CLAUDE.md | `writing-for-agents` |
| 要寫或改 `.ps1` | `ps1-authoring`（有安裝才有） |
| 要改 Big5 舊檔（`.pas`／`.dfm`／`.sql`）、檔案變亂碼 | `big5-edit`（有安裝才有） |

## Claude Code 專屬的部分怎麼辦
正本是寫給 Claude Code 的，裡面有你沒有的東西：
- `AskUserQuestion`：改用文字一次列出所有問題與選項
- 子 agent、model 選擇、hook、plugin、slash command：你沒有就接受沒有，相關規則靠自律遵守
- handoff.md 的「更新者」寫 `Codex`，不要寫 Claude Code

## 不要動
- `~/.claude/` 底下的任何檔案（唯讀參考，由 Claude Code 維護）
