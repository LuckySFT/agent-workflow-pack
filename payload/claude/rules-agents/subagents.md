# 子 agent 與模型選擇

- 已設定固定模型的子 agent（`scout`、`reviewer`、`web-reader`）直接使用，呼叫時不要另外指定 model
  （呼叫時的 model 參數優先序最高，會蓋掉 agent 檔的設定）。
- 找「某個東西在哪裡、被誰呼叫」優先用 `scout`，不用 Explore（Explore 在訂閱方案下跑 Opus，成本高）。
- 程式碼改完要審查時交給 `reviewer`，附上變更範圍與必須成立的條件。
- 要讀大量網頁（README、官方文件）時交給 `web-reader`。
- 臨時派工（general-purpose 等）依任務指定 model：
  - haiku：搜尋、讀檔、讀網頁、整理 log 或測試輸出——讀得多、回報少、結果可檢查
  - sonnet：需要判斷但範圍明確——寫測試、審查、單一模組的實作
  - 不指定（沿用主對話模型）：架構判斷、跨模組修改、出錯代價高的工作
- 派工時用一句話說明選了哪個模型、為什麼。
