# Android Termux 部署 SOP — RFID Forwarder

**目標**：用 21.5" Android Kiosk 直接跑 `forwarder.py`，**省掉 Pi Zero 2W（NT$1,100/車）**。

**這份文件假設你完全沒玩過 Termux。** 跟著做。

---

## ⚠️ 開始前必須確認的 3 件事

### 1. Android 版本 ≥ 8.0
打開 Kiosk → 設定 → 關於 → Android 版本。
- ✅ 8.0+：可以裝 Termux
- ❌ 7 或更舊：不能裝，這條路斷了，要退回 Pi

### 2. Kiosk **不能是 ROM 鎖死的封閉系統**
測試方法：能不能從 Chrome 或 USB 安裝 APK？
- ✅ 設定裡有「未知來源安裝」可以開：能裝
- ❌ 完全找不到開關、或 ROM 是廠商鎖定的：不能裝，退回 Pi

### 3. Kiosk 平板有 USB 孔可以插隨身碟 / OTG
傳檔案進去用的。**或者 Kiosk 能連學校 WiFi**（用 `adb` 也可以但較進階）。

**3 條都過 → 繼續看下去。任何一條不過 → 直接用 Pi 方案。**

---

## 📦 你會裝的東西

**v1.58.5 起只需要裝 2 個 APK**——`forwarder.py` 從頭到尾沒用到 Termux:API 的任何功能
（原本文件把它列「選用」，實際上連選用都用不到，直接不裝）。

| 軟體 | 作用 | 來源 |
|------|------|------|
| **Termux** | Android 上的 Linux 環境 | F-Droid（**不要用 Google Play 版**，已停更新）|
| **Termux:Boot** | 開機自動啟動 | F-Droid |
| Python 3.11 | 跑 forwarder.py | 下面的一鍵腳本自動裝 |
| `forwarder.py` | 我們的程式 | 下面的一鍵腳本自動抓 |

---

## 🔧 安裝步驟（第一次，10–15 分鐘）

### Step 1：先在電腦下載 F-Droid 上的 APK

⚠️ **絕對不要用 Google Play 上的 Termux**（2020 後停更新，跑 Python 會壞）。

電腦瀏覽器打開：

1. https://f-droid.org/repo/com.termux_1020.apk → 下載 Termux APK
2. https://f-droid.org/repo/com.termux.boot_7.apk → 下載 Termux:Boot APK

把這 2 個 APK 放進 USB 隨身碟。

### Step 2：在 Kiosk 上裝這 2 個 APK

1. 暫時把 Kiosk 退出全螢幕（一般是長按角落 / 輸入密碼）
2. 開啟「檔案管理」→ 從 USB 隨身碟複製 2 個 APK 到 Download 資料夾
3. 點開 APK → 同意「允許未知來源安裝」→ 安裝

**2 個 app 都要裝**，順序：Termux → Termux:Boot。

### Step 3：跑一鍵安裝腳本

點 Termux 圖示開啟，會看到黑底白字終端機畫面：

```
Welcome to Termux!
~ $ _
```

先手動裝 `curl`（Termux 剛裝好預設沒有）：

```bash
pkg install -y curl
```

接著貼這一行、Enter——這支腳本會自動做完「更新套件、裝 python/git、抓
forwarder.py、設定 .env、設開機腳本」，取代原本手動打十幾行指令的 Step 3–9：

```bash
curl -sSL https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/termux-setup.sh | bash
```

跑到一半會問你 3 個值（跟資訊組長或雲端 `rfid_readers` 表核對）：

```
READER_HOST（reader 的區網 IP，例 192.168.3.35）：
READER_UID（雲端 rfid_readers 表的 uid，例 school-a-cart-1）：
READER_SECRET（雲端對應的 32 字元亂數密鑰）：
```

輸完 Enter 繼續，跑完會自動測試連線 8 秒，畫面上應該看到：

```
2026-06-12 14:30:00 [INFO] Starting forwarder: reader=192.168.3.35:8080 ...
2026-06-12 14:30:00 [INFO] Connected to reader 192.168.3.35:8080
2026-06-12 14:30:01 [INFO] Reader initialized: power=30dBm antenna=3 device=0001
2026-06-12 14:30:01 [INFO] Forwarder running. Ctrl+C to stop.
2026-06-12 14:30:15 [INFO] report ok: seen=48 expected=50 missing=2 alarm=False
```

（如果手邊沒有 RFID tag 可以測，看到 `Connected to reader` 那行代表連線正常即可。）

腳本最後會印出接下來還要手動做的 4 個步驟（Termux:Boot 沒辦法用腳本自動化，
需要在 Android 系統設定 GUI 裡點）——直接照著做，對應下面的 Step 4–7。

> 這支腳本可以重跑（例如打錯 `.env` 值），重跑時 `.env` 會問你要不要覆蓋重填。

---

## ⚙️ 設定開機自啟 + 電源管理（Android 系統設定，無法用腳本代勞）

上一步的腳本已經幫你把開機腳本抓好、放到 `~/.termux/boot/start-rfid-forwarder.sh`
並且設好執行權限，不用再手動 `nano` 打一次。剩下這 4 步是 Android 系統設定 GUI 操作，
做完才能重開機驗證：

### Step 4：開啟 Termux:Boot 一次（必須）

**這步是 Termux:Boot 文件沒寫清楚的雷**：

打開 Termux:Boot app 一次（從應用程式列表）。畫面是空的，**這樣就好**，關掉。

從此以後 Android 開機就會自動跑 boot 資料夾裡的腳本。

### Step 5：把 Termux 加進「電池最佳化排除清單」

Android 8+ 預設會把背景 app 殺掉省電，Termux 必須加白名單：

1. Android 設定 → 應用程式 → Termux
2. 電池 → 電池最佳化 → 選 **不要最佳化**

或在 Termux 內直接打：

```bash
am start -n com.android.settings/.Settings\$IgnoreBatteryOptimizationsActivity
# 會跳到設定頁，找 Termux 點允許
```

**Termux:Boot 也要一起加白名單。**

### Step 6：螢幕鎖定也不能殺 Termux

設定 → 螢幕 → 螢幕逾時 → **永不**（Kiosk 機本來就應該這樣）

或如果 Kiosk 螢幕一定要關，至少保持 CPU 不睡（已透過 `termux-wake-lock` 處理）。

### Step 7：開機測試

前面 4 步都做完後再重開 Kiosk 平板（順序很重要——電池白名單/螢幕逾時
沒設好，Android 可能在你還沒測完就把 Termux 殺掉）。

開機後等 1–2 分鐘，回到 Termux 看 log：

```bash
tail -20 ~/rfid-forwarder.log
```

應該看到跟 Step 3 一樣的輸出 — 代表開機自啟成功 ✅

---

## ✅ 24 小時穩定性測試（**這個一定要做完才能出貨**）

把 Kiosk 平板放著跑一整晚，**不要碰它**。

第二天早上看：

```bash
tail -100 ~/rfid-forwarder.log
```

**檢查項目**：

| 檢查 | 通過條件 |
|------|---------|
| log 一直有 `report ok:` 行 | ✅ 每 15 秒一筆 |
| 有沒有 `forwarder exited, restarting in 10s` | ❌ 出現代表跑很久才掛，要查原因 |
| log 檔案大小變化 | ✅ 應該至少 KB 等級成長 |
| 雲端 `stations.last_heartbeat` 持續更新 | ✅ 代表雲端有收到 |

**通過 → 可以開賣這台 Kiosk 配置 ✅**
**沒通過 → 看下面踩雷清單**

---

## 🐛 常見踩雷與解法

### 雷 1：Termux 開機沒自動啟動

可能原因：
- 沒裝 Termux:Boot（檢查應用程式列表）
- 沒開過 Termux:Boot 一次（Step 4）
- 腳本路徑或檔名錯誤（路徑必須是 `~/.termux/boot/`，一鍵腳本應該已經放對位置）
- 腳本權限沒給執行（一鍵腳本會自動 `chmod +x`，手動排查可重跑一次確認）

排查：

```bash
ls -la ~/.termux/boot/
# 看權限欄要有 x（執行）
```

### 雷 2：跑 30 分鐘後 Termux 被殺

原因：電池最佳化白名單沒做。重看 Step 5。

驗證白名單有效：

```bash
termux-wake-lock
ps -ef | grep python
```

### 雷 3：能連 reader 但無法 POST 到雲端

可能原因：
- 學校防火牆擋外網
- DNS 解析失敗（Android 沒拿到 DNS）

排查：

```bash
ping persona-tablet-loan-system.vercel.app
# 不通 = DNS / 防火牆問題

curl https://persona-tablet-loan-system.vercel.app/api/health
# 通了應該回 JSON
```

解法：把 Kiosk 切到 4G 熱點測試，**如果 4G 可以 = 學校防火牆問題**，要找資訊組開放白名單。

### 雷 4：log 一直跳 `reader closed connection`

reader 主動斷你的連線。可能原因：
- 心跳沒送進去（`AT+0001-Linking`）
- reader 的 device ID 不是預設 0001（在 .env 裡改 `READER_DEVICE_ID`）

排查：把 LOG_LEVEL 改成 DEBUG，重跑看 reader 實際回什麼：

```bash
echo "LOG_LEVEL=DEBUG" >> .env
# 重跑
```

### 雷 5：Kiosk Chrome 全螢幕跟 Termux 衝突

不會衝突 — Termux 是背景，Chrome 是前景。
**但** 如果 Kiosk app 用「single task」模式鎖死，可能不允許別的 app 在背景跑。

排查方式：把 Kiosk 模式暫停，看 Termux 還有沒有跑。如果 Kiosk 模式一鎖就停 → 換 Kiosk app（用支援多工的 Kiosk 軟體，如 Fully Kiosk Browser）。

### 雷 6：Android 系統更新打斷 forwarder

Kiosk 機本來就不該自動更新。設定 → 系統 → 系統更新 → 關閉自動更新。

---

## 📋 出貨前 SOP（每台 Kiosk 都跑一次）

不能讓學校老師自己裝 Termux。出貨前你（盛源）要先燒好：

```
1. □ 拿到新 Kiosk → 驗收 Android 版本 ≥ 8
2. □ 連上你工廠 WiFi
3. □ 裝 2 個 APK（Termux + Termux:Boot，不用再裝 Termux:API）
4. □ Termux 內先裝 curl（pkg install -y curl），跑一鍵安裝腳本 termux-setup.sh
   （腳本會自動做完：更新套件、裝 python/git、抓 forwarder.py、寫 .env、設開機腳本）
5. □ 腳本執行中依提示填這台車的 READER_HOST / READER_UID / READER_SECRET
6. □ 開啟 Termux:Boot 一次
7. □ Termux + Termux:Boot 都加電池白名單
8. □ 螢幕逾時設「永不」
9. □ 重開測試 → tail log 確認自啟成功
10. □ 24h 老化測試
11. □ 【借還前端】把 Chrome/PWA 首頁設成借還系統網址
12. □ 【借還前端】綁定本機充電車（擇一，只需一次）：
       A. 開首頁 → 點最上方車名徽章 → 輸入本車代碼（例 703）→ 儲存綁定
       B. 或在 Chrome 開一次 .../?station=703（與 PWA 同源 → 共用 localStorage）
       驗收：首頁頂端顯示正確車名（例「充電車A」）、借車刷卡後直接拍照（不問感應充電車）
13. □ 通過 → 鎖回 Kiosk 全螢幕模式 → 出貨
```

> ⚠️ 第 11–12 步是 v1.52.3 補上的關鍵：系統做成 PWA 後，捷徑啟動會掉 `?station=` 參數，
> **沒綁定 → 借車永遠多一步「感應充電車」、且心跳會打到預設車 703（裝錯不報錯）**。
> 多車一 Kiosk（門口一台管多車）則「不要綁定」，借車才會保留感應車防錯車。

建議：寫一個你內部的 checklist 紙本，每台 Kiosk 跑完打勾、簽名、貼產品序號上去存檔。

---

## 🆘 如果 Termux 方案不通，退回 Pi 方案

任一條無法通過：

- ❌ Android 版本太舊
- ❌ Kiosk ROM 鎖死無法裝 APK
- ❌ 24h 測試失敗（殺進程、記憶體不夠等）
- ❌ Kiosk app 鎖死不允許背景

→ **乾脆放棄折騰，每車加 Pi Zero 2W（NT$1,100）**。
時間 = 錢，鬼打牆 3 天的工時也超過 NT$1,100。

---

## 🎯 PoC 驗證里程碑

| 里程碑 | 通過後可以做什麼 |
|--------|----------------|
| **M1**：Termux 在 Kiosk 安裝完成、`python` 跑得起來 | 確認 ROM 不鎖死 |
| **M2**：手動跑 forwarder.py 能連 reader、能 POST 到雲端 | 確認程式邏輯通 |
| **M3**：開機自啟成功，重開後 5 分鐘內自動跑 | 確認 Termux:Boot 設定對 |
| **M4**：24h 老化測試通過 | **可以開賣 ✅** |
| **M5**：5 台量產試裝都通過 | 量產 SOP 確認 |

---

## 相關檔案

- `forwarder.py` — 主程式（跟 Pi 版同一份）
- `termux-setup.sh` — Termux 一鍵安裝腳本（v1.58.5 新增，取代手動 Step 3–9）
- `termux-boot.sh` — 開機自啟腳本原始碼（一鍵腳本會自動抓這份放到 `~/.termux/boot/`）
- `README.md` — Pi 部署主文件
- `.env.example` — 環境變數範本
- `app/api/rfid/scan/route.ts` — 雲端接收端 API
