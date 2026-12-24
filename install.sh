#!/usr/bin/env bash
#
# RFID Forwarder 一鍵安裝（Raspberry Pi OS / Debian / Ubuntu）
#
# 用法：
#   curl -sSL https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/install.sh | sudo bash
#
# 或先 clone：
#   sudo bash docs/rfid-forwarder/install.sh
#
set -euo pipefail

INSTALL_DIR="/opt/rfid-forwarder"
SERVICE_NAME="rfid-forwarder"
GIT_RAW_BASE="https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main"

if [[ "${EUID}" -ne 0 ]]; then
  echo "請用 sudo 執行此腳本"
  exit 1
fi

echo "==> [1/6] 安裝系統套件 (python3-venv, curl)"
apt-get update -qq
apt-get install -y python3 python3-venv python3-pip curl >/dev/null

echo "==> [2/6] 建立 $INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# 下載檔案（若已從 repo clone 跑，跳過下載）
if [[ -f "$(dirname "$0")/forwarder.py" && "$(dirname "$0")" != "$INSTALL_DIR" ]]; then
  echo "==> [3/6] 從本地 repo 複製檔案"
  cp "$(dirname "$0")/forwarder.py" "$INSTALL_DIR/"
  cp "$(dirname "$0")/requirements.txt" "$INSTALL_DIR/"
  cp "$(dirname "$0")/rfid-forwarder.service" "$INSTALL_DIR/"
  [[ -f "$(dirname "$0")/.env.example" ]] && cp "$(dirname "$0")/.env.example" "$INSTALL_DIR/"
else
  echo "==> [3/6] 從 GitHub 下載最新檔案"
  curl -fsSL "$GIT_RAW_BASE/forwarder.py" -o forwarder.py
  curl -fsSL "$GIT_RAW_BASE/requirements.txt" -o requirements.txt
  curl -fsSL "$GIT_RAW_BASE/rfid-forwarder.service" -o rfid-forwarder.service
  curl -fsSL "$GIT_RAW_BASE/.env.example" -o .env.example
fi

echo "==> [4/6] 建立 Python venv 並裝套件"
python3 -m venv venv
./venv/bin/pip install --upgrade pip >/dev/null
./venv/bin/pip install -r requirements.txt >/dev/null

echo "==> [5/6] 安裝 systemd service"
cp rfid-forwarder.service /etc/systemd/system/
systemctl daemon-reload

# 預設使用者 pi（Raspberry Pi OS）；其他發行版可改
chown -R pi:pi "$INSTALL_DIR" 2>/dev/null || chown -R "$SUDO_USER:$SUDO_USER" "$INSTALL_DIR" 2>/dev/null || true

echo "==> [6/6] 完成！"
echo ""
echo "下一步："
echo "  1. cp $INSTALL_DIR/.env.example $INSTALL_DIR/.env"
echo "  2. nano $INSTALL_DIR/.env       # 填 READER_HOST / READER_UID / READER_SECRET"
echo "  3. sudo systemctl enable --now $SERVICE_NAME"
echo "  4. sudo journalctl -u $SERVICE_NAME -f       # 看 log"
echo ""
