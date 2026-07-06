# RFID Forwarder v2 整合 SOP（一鍵跑通整套）

> 適用情境：你已經有 reader 連得上、Termux 裝好、抗金屬 tag 貼好車殼
> 這份文件帶你「**從這一步走到 Kiosk 紅屏響警報**」

完整路徑：
**Reader → forwarder → 雲端 API → KioskHome 警報播放**

---

## ✅ 前置檢查（每一項都要 yes）

```
□ Reader 開機 + IP 可 ping（如 192.168.1.10）
□ Reader Web GUI 進得去（http://192.168.1.10:8080）
□ 21.5" Android Termux 裝好 + 跑得起 Python
□ 抗金屬 tag 貼在充電車 2-4 面，reader 能讀到
□ Neon Launch 已開通（DB 可寫）
□ Dashboard 進得去（PIN 1234 用過）
□ 知道你要綁的 station_code（例如 703）
```

---

## 🔧 Step 1：在 Neon DB 跑 SQL migration

開 Neon SQL Editor，貼上：

```sql
-- 加 cart_rfid_tags 欄位
ALTER TABLE stations ADD COLUMN IF NOT EXISTS cart_rfid_tags TEXT[];

COMMENT ON COLUMN stations.cart_rfid_tags IS
  'v1.36.3 基本版整車管理：車殼上的 RFID tag UID 列表';
```

按 Run。看到「Success」就好。

---

## 🔧 Step 2：抓 reader 實際讀到的 EPC

回到 reader Web GUI（http://192.168.1.10:8080），進「All in one set」：

```
1. 把 tag 貼在充電車車殼上（已做）
2. 「Input AT Command」打：AT+0001-Scan:1
3. Send
4. 看下方 textarea 跳出：
   +EPC+0001-...:E20020197704022516917268:00000
   +EPC+0001-...:E280116060000208EB13A861:00000
5. 抄下 24 字元 hex（: 之間的那段）
6. 把 reader 換邊讀（或拍 360 度）確認每張 tag 的 EPC 都抄到
```

**抄好你的 N 張 tag 完整 EPC 列表**（例 2 張）：
- `E20020197704022516917268`（車殼正面）
- `E280116060000208EB13A861`（車殼背面）

---

## 🔧 Step 3：產 reader_secret

開電腦的 PowerShell 或任何 terminal：

```bash
# 用 Node 一行產 32 字元亂數
node -e "console.log(require('crypto').randomBytes(16).toString('hex'))"
```

或用 openssl：
```bash
openssl rand -hex 16
```

**抄下這串 secret**（例 `d4f8a2b1c7e3f9...`）。

---

## 🔧 Step 4：在 Neon DB 註冊這台 reader + 設 cart_rfid_tags

開 Neon SQL Editor：

```sql
-- 1. 找你的 station_id（取代 703 為你的 station_code）
SELECT id, station_code, name FROM stations WHERE station_code = '703';
-- 抄下 id（UUID）

-- 2. 註冊 reader
INSERT INTO rfid_readers (station_id, reader_uid, reader_secret)
VALUES (
  '貼上 station UUID',
  '703-reader-1',                                -- 自己取名，唯一即可
  '貼上 Step 3 產的 secret'
);

-- 3. 設 cart_rfid_tags（基本版 = 整車管理）
UPDATE stations
SET cart_rfid_tags = ARRAY[
  'E20020197704022516917268',  -- 你 Step 2 抄的 EPC 1
  'E280116060000208EB13A861'   -- 你 Step 2 抄的 EPC 2
]
WHERE station_code = '703';
```

驗證：

```sql
SELECT station_code, cart_rfid_tags FROM stations WHERE station_code = '703';
-- 應該看到 {E20020..., E280116...}
```

---

## 🔧 Step 5：把 forwarder code 抓到 21.5" Termux

在 21.5" Termux 上：

```bash
cd ~/persona-rfid-forwarder
git pull
# 應該看到 forwarder.py 有更新（從 v1 raw TCP 變成 v2 HTTP polling）

ls
# 應該看到 forwarder.py, requirements.txt, .env.example
```

---

## 🔧 Step 6：設 .env

```bash
cp .env.example .env
nano .env
```

填這 3 個必填：

```
READER_HOST=192.168.1.10                        # 你 reader 的 IP
READER_UID=703-reader-1                         # 跟 Step 4 INSERT 的 reader_uid 一樣
READER_SECRET=貼上 Step 3 產的 secret
```

其它預設就好。
**Ctrl+X → Y → Enter** 存檔離開 nano。

---

## 🔧 Step 7：跑 forwarder 手動測

```bash
set -a; source .env; set +a
python forwarder.py
```

**預期 5 秒內看到**（沒讀到 tag 的話）：

```
2026-06-17 14:30:00 [INFO] Starting forwarder v2: reader=http://192.168.1.10:8080/webpage6.txt ...
2026-06-17 14:30:00 [INFO] Init reader: ORSIN=AT+0001-Scan:1&
2026-06-17 14:30:10 [INFO] report basic: cart_present=False seen=0 missing=2 alarm=False
```

**把 tag 放回 reader 範圍內**（或 reader 朝充電車打）：

```
2026-06-17 14:30:20 [INFO] report basic: cart_present=True seen=2 missing=0 alarm=False
```

**`cart_present=True` 出現 = 整套通了！** ✅

---

## 🧪 Step 8：實際 demo「車推走 → 警報」

### 場景 A：手動模擬（不用真的推車，最快）

```
1. 21.5" 開 Chrome 進 KioskHome：
   https://persona-tablet-loan-system.vercel.app/?station=703
2. 觸碰螢幕一下解鎖 audio
3. 把抗金屬 tag 從車殼撕下，放遠到 reader 讀不到的位置（>5 公尺）
4. 等 30 秒（forwarder 每 10 秒上報 + 連續 3 次都讀不到才觸發）
5. KioskHome 應該紅屏 + 響警報音 ✅
6. tag 拿回車殼 → 30 秒內 KioskHome 自動恢復
```

### 場景 B：真的推走充電車（給老闆看 demo）

```
1. 同上設定 KioskHome 全螢幕在現場
2. 把充電車推離 reader 範圍 5 公尺以上
3. 30 秒內：
   - 21.5" Kiosk 紅屏 + 響警報
   - dashboard 出現警報橫幅
   - Email 通知資訊組長（如果設定了）
4. 推回 → 自動解警報
```

**就是 reels 拍片要呈現的效果！**

---

## 🚀 Step 9：開機自啟（出貨前必做）

跟著 `TERMUX_DEPLOYMENT.md` Step 9-13：

```bash
mkdir -p ~/.termux/boot
nano ~/.termux/boot/start-rfid-forwarder.sh
```

貼進去：

```bash
#!/data/data/com.termux/files/usr/bin/sh
termux-wake-lock
cd ~/persona-rfid-forwarder
set -a
. ./.env
set +a
while true; do
  python forwarder.py >> ~/rfid-forwarder.log 2>&1
  sleep 10
done
```

```bash
chmod +x ~/.termux/boot/start-rfid-forwarder.sh
```

打開 Termux:Boot app 一次（從 app 列表）。
之後 21.5" 開機就會自動跑 forwarder。

---

## 🛟 常見問題

### Q1：forwarder 跑了但 `cart_present` 一直 False

- 確認 reader 真的讀到 tag（去 Web GUI 看 textarea 跳不跳）
- 確認 `cart_rfid_tags` 跟 reader 讀到的 EPC **一字不差**（大小寫、長度）
  ```sql
  SELECT cart_rfid_tags FROM stations WHERE station_code = '703';
  ```

### Q2：forwarder 回 401 Unauthorized

- READER_UID 跟 rfid_readers 表的 reader_uid 不一致
- READER_SECRET 跟 rfid_readers.reader_secret 不一致
- 兩個都核對一遍

### Q3：HTTP 連 reader 失敗

```bash
curl -X POST "http://192.168.1.10:8080/webpage6.txt" \
     -H "Content-Type: application/x-www-form-urlencoded" \
     -d "GETSTA&"
```
應該回 JSONP。回不了 → reader 沒連網或 IP 變了。

### Q4：KioskHome 看不到紅屏 / 沒響

- KioskHome 是否真的進去 `?station=703`（你綁的 station）
- 是否觸碰過螢幕解鎖 audio（autoplay policy）
- 警報延遲：forwarder 上報 10 秒 + 連 3 次 debounce = 約 30-40 秒才響

---

## 📋 整套整合 checklist

```
□ Step 1: SQL migration 跑完
□ Step 2: 抄下實際 EPC（2-4 張）
□ Step 3: 產 reader_secret
□ Step 4: Neon 註冊 reader + 設 cart_rfid_tags
□ Step 5: Termux git pull 抓新 forwarder
□ Step 6: 設 .env
□ Step 7: 手動跑 forwarder 看 cart_present=True
□ Step 8: 21.5" 開 KioskHome → tag 撕掉看警報觸發
□ Step 9: 設定開機自啟
```

全部 ✅ = 整套完成，可以拍 reels + demo 給老闆/學校 🚀

---

## 相關檔案

- `forwarder.py` — Forwarder 主程式（v2 HTTP polling）
- `.env.example` — 環境變數範本
- `README.md` — 部署主文件
- `TERMUX_DEPLOYMENT.md` — Android Termux 完整部署 SOP
- `app/api/rfid/scan/route.ts` — 雲端接收端
- `supabase/migrations/v1.36.3_basic_cart_rfid_tags.sql` — DB schema migration
