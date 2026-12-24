#!/data/data/com.termux/files/usr/bin/sh
#
# Termux:Boot 自動啟動腳本
# 用法：
#   1. 抓檔到正確位置：
#      mkdir -p ~/.termux/boot
#      curl -o ~/.termux/boot/start-rfid-forwarder.sh \
#        https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/termux-boot.sh
#      chmod +x ~/.termux/boot/start-rfid-forwarder.sh
#
#   2. 打開 Termux:Boot app 一次（啟用服務）
#   3. 設 Termux + Boot + API 電池白名單
#   4. 重開 21.5" → 自動跑
#
# 功能：
#   - 開機時自動 git pull 抓最新版
#   - 跑 forwarder
#   - 死了 10 秒後自動重啟

termux-wake-lock

# 自動拉最新版（每次重開機都更新）
cd ~/persona-rfid-forwarder
git pull >> ~/update.log 2>&1

# 切到 forwarder 資料夾載入 .env
set -a
. ./.env
set +a

# 跑 forwarder，斷掉自動重啟
while true; do
  python forwarder.py >> ~/rfid-forwarder.log 2>&1
  echo "[$(date)] forwarder exited, restarting in 10s" >> ~/rfid-forwarder.log
  sleep 10
done
