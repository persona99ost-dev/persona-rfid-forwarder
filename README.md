# RFID Forwarder

文星 WS-RFIDALL-8 UHF RFID Reader → 雲端 tablet-loan-system 的橋接程式。

對應 v1.36 RFID 整合骨架（`supabase/migrations/v1.36.0_rfid_skeleton.sql`、`app/api/rfid/scan/route.ts`）。

完整架構說明：[`docs/RFID_ARCHITECTURE.md`](../RFID_ARCHITECTURE.md)（**先讀那份再看本檔**）。

---

## ⚠️ **重要：兩種版本，同一份 forwarder 跑**

| 版本 | tag 數量 | tag 貼哪 | reader 位置 | 雲端邏輯 |
|------|---------|---------|------------|---------|
| 🟢 **基本版（整車）** | 4 片 | 車殼 4 面 | 教室角落朝充電車打 | 任一片在 = 車在 |
| 💎 **付費版（個別平板）** | 50 片 | 每片平板背面 | 充電車內車頂朝下 | 算 expected vs missing |

**forwarder.py 本身完全一樣** — 它只是「把 reader 看到的所有 EPC 上報雲端」。
雲端 `/api/rfid/scan` 根據 DB 設定自動分流走基本版或付費版邏輯。

---

## ⚠️ **forwarder.py v1 已棄用（2026-06-17）**

原版 (commit `8cd02b7`) 假設 reader 走 raw TCP socket 推 EPC — **這是錯的**。

實測 2026-06-17 確認 reader 真實協定：

- ✅ **HTTP polling** 到 `http://<reader-ip>:8080/webpage6.txt`
- ✅ POST `application/x-www-form-urlencoded`
- ✅ Body: `ORSIN=AT+0001-Scan:1&` 啟動掃描
- ✅ Body: `GETSTA&` 每 2 秒輪詢
- ✅ Response: JSONP `settingsCallback({...,"ORMEG":"+EPC+..."})`

**v2 待寫**（等抗金屬 tag 到貨後實作 + 跑通整套）。

完整協定逆向工程紀錄：`DEVLOG.md` v1.36.2 條目。

---

## 為什麼需要 forwarder

雲端 (Vercel serverless) 沒辦法主動連到學校 LAN 內的 reader，所以必須有「常駐主機」在學校網路內：

- HTTP 連 reader（同 LAN，例 192.168.x.x:8080）
- 解析 EPC → 匯總 → 用 HTTPS 推到雲端 `/api/rfid/scan`

推薦的 forwarder 主機（**按優先順序**）：

1. **Android Kiosk + Termux**（NT$0，省 Pi 錢）→ 詳見 **[TERMUX_DEPLOYMENT.md](TERMUX_DEPLOYMENT.md)**
   - 用充電車本來就有的 21.5" Android 平板跑
   - 適合：Android 8+、ROM 不鎖死的 Kiosk
   - 風險：Termux:Boot 設定 + 電池白名單要踩雷
2. **Raspberry Pi Zero 2W**（NT$1,100/車）
   - 體積信用卡的一半、藏在充電車內
   - Termux 方案行不通才用
3. **Raspberry Pi 3 / 4**（NT$1,500–2,200）
   - 已有 Pi 4 在手才用
4. 學校現有的 Linux server / Windows 機（測試用）

## 架構

```
┌──────────────────┐ TCP 8080 ┌────────────┐  HTTPS POST  ┌──────────────────┐
│ WS-RFIDALL-8     │ ◄─────► │ Raspberry  │ ──────────► │ Vercel           │
│ 192.168.3.35     │   AT    │ Pi         │              │ /api/rfid/scan   │
│ + 8dBi 圓極化天線│ command │ forwarder  │              │ + Neon Postgres  │
└──────────────────┘         └────────────┘              └──────────────────┘
   ▲                                ▲
   │ EPC                            │ heartbeat 5s
   │ 抗金屬 tag × 50                │ report   15s
   │                                │
└─50 片平板 in 充電車──┘
```

## 快速安裝（Raspberry Pi）

```bash
# 1. 在 Pi 上 clone 本 repo
git clone https://github.com/persona99ost-dev/persona-rfid-forwarder.git
cd persona-rfid-forwarder

# 2. 一鍵安裝
sudo bash install.sh

# 3. 設定環境變數
sudo cp /opt/rfid-forwarder/.env.example /opt/rfid-forwarder/.env
sudo nano /opt/rfid-forwarder/.env
#   填：READER_HOST / READER_UID / READER_SECRET

# 4. 啟動 service
sudo systemctl enable --now rfid-forwarder

# 5. 看 log
sudo journalctl -u rfid-forwarder -f
```

## 手動安裝

```bash
sudo mkdir -p /opt/rfid-forwarder
sudo cp forwarder.py requirements.txt rfid-forwarder.service .env.example /opt/rfid-forwarder/
cd /opt/rfid-forwarder
sudo python3 -m venv venv
sudo ./venv/bin/pip install -r requirements.txt
sudo cp .env.example .env
sudo nano .env                                   # 填值
sudo cp rfid-forwarder.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now rfid-forwarder
```

## 在雲端註冊 reader（一次性）

裝完 forwarder 後，要在 Neon 加一筆 reader 紀錄拿到 secret：

```sql
-- 1. 先找出 station_id（充電車 UUID）
SELECT id, station_code, name FROM stations WHERE station_code = 'A1';

-- 2. 加 reader（reader_secret 用 openssl rand -hex 32 產）
INSERT INTO rfid_readers (station_id, reader_uid, reader_secret)
VALUES (
  '<貼上 station_id>',
  'school-a-cart-1',           -- 自己取，全系統唯一
  '<貼上 openssl rand -hex 32 的結果>'
);

-- 3. 把這兩個值填到 /opt/rfid-forwarder/.env 的 READER_UID / READER_SECRET
```

接著平板的 RFID tag 也要綁進去：

```sql
INSERT INTO slot_rfid (slot_id, rfid_tag_uid, bound_by_email)
VALUES
  ('<slot_id>', 'E20020197704022516917268', 'jeff@persona.com'),
  ('<slot_id>', 'E20020197704022516917269', 'jeff@persona.com');
```

## Windows 測試（不裝 systemd）

```powershell
cd docs\rfid-forwarder
python -m venv venv
.\venv\Scripts\Activate.ps1
pip install -r requirements.txt

# 暫時設環境變數
$env:READER_HOST = "192.168.3.35"
$env:READER_UID = "test-reader"
$env:READER_SECRET = "test-secret"
$env:API_URL = "https://persona-tablet-loan-system.vercel.app/api/rfid/scan"
$env:LOG_LEVEL = "DEBUG"

python forwarder.py
```

正常 log 會像這樣：
```
2026-06-12 14:30:00 [INFO] Starting forwarder: reader=192.168.3.35:8080 api=...
2026-06-12 14:30:00 [INFO] Connected to reader 192.168.3.35:8080
2026-06-12 14:30:01 [INFO] Reader initialized: power=30dBm antenna=3 device=0001
2026-06-12 14:30:01 [INFO] Forwarder running. Ctrl+C to stop.
2026-06-12 14:30:15 [INFO] report ok: seen=48 expected=50 missing=2 alarm=False
2026-06-12 14:30:30 [INFO] report ok: seen=50 expected=50 missing=0 alarm=False
```

## 設定參數

詳見 `.env.example`，重要的有：

| 變數 | 預設 | 說明 |
|------|------|------|
| `READER_HOST` | `192.168.3.35` | reader 的 LAN IP |
| `READER_UID` | (空) | 必填，雲端註冊的識別 |
| `READER_SECRET` | (空) | 必填，雲端對應 secret |
| `REPORT_INTERVAL_SEC` | 15 | 每幾秒上報雲端 |
| `TAG_TTL_SEC` | 30 | tag 多久沒看到視為消失 |
| `INIT_POWER_DBM` | 30 | 發射功率（5–30，台灣 NCC 上限 30）|
| `INIT_ANTENNA` | 3 | 1=右、2=左、3=雙 |

## 觸發警報的邏輯

雲端 `/api/rfid/scan` 端的演算法（見 `app/api/rfid/scan/route.ts`）：

1. 比對 `seenTags` vs `expected_tags`（slot 應該有平板的 RFID）
2. `missing = expected - seen`
3. 連續 **3 次** 30 秒內的回報都缺同一張 tag → 觸發 `stations.alarm_active = true`
4. KioskHome 介面播警報音效 + 紅屏

debounce 是為了避免「平板移到車外幾秒充電線拔太久」這種誤判。

## 常見問題

### Q1: forwarder 在學校 LAN，怎麼確定能連到 vercel？

```bash
curl -X POST https://persona-tablet-loan-system.vercel.app/api/rfid/scan \
  -H "Authorization: Bearer test" \
  -H "Content-Type: application/json" \
  -d '{"readerUid":"x","seenTags":[]}'
# 預期：401 Reader 未登錄或停用（代表能連到，只是還沒註冊）
```

### Q2: 怎麼測 reader 真的有送 EPC？

```bash
# 在 Pi 上直接 nc 看 raw 資料
nc 192.168.3.35 8080
# 應該看到 +EPC+0001-...:E2002019...:00000
```

### Q3: 一台充電車要幾片 tag？

50 片（每個 slot 一片），抗金屬 UHF EPC Gen2，文星可代購 NT$10–15/片。

### Q4: 多台充電車怎麼辦？

兩種架構：
- **一台 reader 一台 Pi**（每車一組，最穩，~NT$5,000/車）
- **一台 Pi 連多台 reader**（forwarder 改成多 reader instance，省 Pi 錢但較複雜）

v1 先做單 reader/單車。

## 維運

```bash
# 看 log
sudo journalctl -u rfid-forwarder -f

# 重啟
sudo systemctl restart rfid-forwarder

# 暫停（測試期用）
sudo systemctl stop rfid-forwarder

# 改設定後要 reload
sudo nano /opt/rfid-forwarder/.env
sudo systemctl restart rfid-forwarder
```

## 更新

```bash
cd /opt/rfid-forwarder
sudo curl -fsSL https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/forwarder.py -o forwarder.py
sudo systemctl restart rfid-forwarder
```

## 安全考量

- `.env` 內含 `READER_SECRET`，檔案權限應為 `600`：
  ```bash
  sudo chmod 600 /opt/rfid-forwarder/.env
  ```
- forwarder 走 HTTPS 上傳雲端，secret 不會明文走 LAN
- Reader 本身的 8080 port 在學校內網，避免暴露到外網
- 建議學校防火牆設定：reader IP 只允許 forwarder Pi 對它建立連線

## 相關檔案

- `app/api/rfid/scan/route.ts` — 雲端接收端 API
- `supabase/migrations/v1.36.0_rfid_skeleton.sql` — DB schema
- `docs/V1.36_RFID_INTEGRATION_PLAN.md` — 完整整合規劃文件
