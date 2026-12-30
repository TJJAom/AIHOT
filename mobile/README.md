# 日耕 iOS App 與推播 Worker

分支 `ios/app`，不動正式 `main` 與後端。兩個部分：

| 目錄 | 內容 | 在哪裡跑 |
|---|---|---|
| `mobile/ios/` | SwiftUI 原生閱讀 App「日耕」（XcodeGen 專案） | Mac + Xcode |
| `mobile/push-worker/` | Cloudflare Worker：輪詢網站公開 API，對新文章發 APNs 推播 | Cloudflare（任一台有 Node 的機器部署） |

Mac 端接手請直接讀 **`mobile/ios/CLAUDE-MAC-交接.md`**，裡面是逐步指令。

## App 做了什麼

- 五個分頁：精選（含熱點橫條、分類篩選、同事件分組）、全部動態（搜尋、相關度排序、主題建議）、日報（最新一期＋往期）、主題（分組／主題詳頁）、我的（收藏、主題、字級、通知、關於）。
- 文章頁：`/api/site/items/{id}` 的 `body.zh` 以原生 SwiftUI 渲染（自寫 HTML 區塊解析，不用 WebView），支援小標目錄、清單、引文、程式碼、表格、圖片、連結、Dynamic Type 與字級倍率；`body` 為 null 或 `summary-only` 時明確顯示狀態並仍提供原文連結。
- 名詞解釋：網站標好的名詞（文章頁資料的 `modules.glossary`）在導讀與內文第一次出現的地方加點狀底線（`Core/TermMarks.swift`，找位置的規則和網站後端相同）。點一下從底部升起小卡（`Features/Item/TermCard.swift`）：一句解釋、它在這篇裡的角色；再點開維基百科或官網（App 內的 Safari，`UI/WebPage.swift`）、站上提過它的文章（`Features/Item/TermArticlesView.swift`）。
- 文字可選取（「我的 → 閱讀」，預設開）：文章、事件與日報導讀的文字都走 `UI/ReadingText.swift`。開著時用 UITextView 畫，長按選一個詞就有系統的「查詢」「翻譯」；關掉時用 SwiftUI 的 Text。
- 事件頁 `/api/site/stories/{publicId}`、同事件報導 `/api/site/groups/{factId}/reports`。
- 38 套主題加自訂主題（結構在 `AIHot/Theme/AppTheme.swift`，清單在 `ThemeCatalog.swift`）：預設「日耕原色」即網站的淺色＋深色色票；深淺色可以單獨切換，部分主題有自己的頁面背景與會發光、會浮起的卡片。
- 用聽的（`AIHot/Speech/`）：文章、日報、精選都能播報，背景與鎖定畫面可控制。精選速覽（`Features/Deck/`）一張一張滑著看，可以邊聽邊翻。
- 分享圖卡（`Features/Share/`）：文章與日報做成帶 QR Code 的圖，配色跟著主題。
- 接著讀：文章最下面接列表裡的下一篇（`Storage/ReadingQueue.swift`）；日期列可以整天標為已讀；同一件事的報導讀過一篇就一起算已讀。
- 桌面小工具（`AIHotWidgets/`，App 內的 extension）：今日精選、熱點榜，主畫面與鎖定畫面都能放；自己讀公開 API，不和 App 共用資料。Siri 與捷徑（`AIHot/Intents/`）：「日耕的今日精選」「日耕的熱點榜」。「我的 → 小工具與 Siri」有預覽和加入步驟。
- 收藏、已讀與閱讀足跡只存本機。
- 推播：第一次開啟詢問授權，device token 送到 Worker 的 `POST /devices`；可選「只推精選／全部動態」與類別。點通知直接開文章（`itemId`）。URL scheme `aihot://items/<id>`、`aihot://story/<id>`、`aihot://daily/<yyyy-mm-dd>`，也接受網站 https 連結。
- 網路層：單一 `APIClient` actor，ETag／304、503 `Retry-After`、404、離線都有對應錯誤文字；相對媒體 URL 以網站基底解析。
- `AIHotTests/`：用 2026-11-04 抓下的真實回應（`Fixtures/`）驗證 Codable 契約與 HTML 解析；另有主題（每一套的對比）、已讀與接著讀、播報文字、深連結等純邏輯。

## Worker 做了什麼

- `*/5 * * * *` 讀 `/api/site/timeline?limit=40`（精選）與 `/api/site/pool?tab=time&page=1`（全部），與 KV 內已見過的文章 ID 比對；新文章（6 小時內進站、分數 ≥ `MIN_SCORE`）才推。
- 第一次執行只記錄現狀、不推送，避免一次推出幾十篇。
- 每台裝置依自己的範圍／類別取候選：≤ `MAX_INDIVIDUAL_PER_RUN` 則逐篇推（點開即文章），否則合併成一則摘要。
- APNs provider token（ES256 JWT）用 WebCrypto 簽，50 分鐘快取；410／BadDeviceToken 自動刪除裝置。
- `/admin/*` 需 `Authorization: Bearer <ADMIN_TOKEN>`：`GET /admin/stats`、`POST /admin/run?dry=1`、`POST /admin/test`、`POST /admin/reset-seen`。

## 尚未核定／未驗證

- APNs `.p8` 金鑰、Key ID、Team ID 只放進 `wrangler secret`，不進 Git、不進 App。
- 帳號同步收藏、付費牆、管理功能：未做，也未假設後端支援。
