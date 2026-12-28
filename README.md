# 跨 agent 工作流懶人包

讓 Claude Code 與 Codex 用同一套方式開專案、開工、收工、交接：

- **專案三檔**：`AGENTS.md`（跨 agent 專案藍圖）、`CLAUDE.md`（只導入 AGENTS.md）、`handoff.md`（交接檔）
- **三句話**：「初始化專案」建三檔、「開工」讀交接檔報告進度、「收工」寫交接檔並 commit
- **換 agent 不斷線**：今天用 Claude Code 收工，明天用 Codex 開工，讀的是同一份交接檔

## 介紹影片

[`docs/intro-video.mp4`](docs/intro-video.mp4)（4 分鐘，1080p）：為什麼需要這套做法、專案三檔分工、「初始化專案／開工／收工」怎麼用。
在 GitHub 點開後按「View raw」下載觀看。影片只是介紹，安裝不需要它。

## 安裝

把下面這句貼給 Claude Code 或 Codex（在哪個目錄都可以）：

```
請 clone https://github.com/LuckySFT/agent-workflow-pack ，讀裡面的 INSTALL.md，照步驟幫我安裝。
```

agent 會先檢查環境、預演給你看要改哪些檔，你同意後才會寫入。你原本的 `CLAUDE.md`／`AGENTS.md` 不會被覆蓋。

## 裝了什麼

| 位置 | 內容 |
|---|---|
| `~/.claude/CLAUDE.md` | 一段全域規則（標記區塊內，原有內容保留） |
| `~/.claude/skills/` | `project-init`、`startup`、`shutdown`、`writing-for-agents` |
| `~/.codex/AGENTS.md` | 指路段落：讓 Codex 讀上面同一份規則與 skill（有選才裝） |

以下三組是可選的，安裝時 agent 會問你要不要裝：

| 組別 | 位置 | 內容 |
|---|---|---|
| rules | `~/.claude/rules/` | `code-review`（Critical／Major／Minor 分級）、`debugging`（先找根因再修）、`documentation`（何時該留文件） |
| 子 agent | `~/.claude/agents/`、`~/.claude/rules/subagents.md` | `scout`（Haiku 搜尋）、`reviewer`（Sonnet 審查）、`web-reader`（Haiku 讀網頁），以及何時派哪個、用哪個模型的規則。會連 rules 一起裝 |
| 通用 skill | `~/.claude/skills/` | `ps1-authoring`（5.1／7 都能跑的 .ps1）、`big5-edit`（Big5 舊檔安全編輯） |

`writing-for-agents` 來自 [mattpocock/skills](https://github.com/mattpocock/skills)，MIT 授權，未修改，授權條款見該目錄的 `LICENSE`。

## 移除

對 agent 說「照 INSTALL.md 的『完整移除』幫我移除跨 agent 工作流」，或自己執行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

## 裝完之後

規則和 skill 是你的了，可以自己改。之後有新的做法會用 prompt 分享，請你的 agent 照著調整，不需要重裝。
注意：重跑安裝會把你改過的 skill、rule、agent 與規則區塊蓋回原版（原本的會備份到 `~/.claude/backups/`）。
