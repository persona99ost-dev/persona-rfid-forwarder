#!/data/data/com.termux/files/usr/bin/sh
#
# RFID Forwarder — Termux 一鍵安裝腳本
#
# 用法（在 Termux 裡貼這一行，Enter）：
#   curl -sSL https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/termux-setup.sh | bash
#
# 這支腳本會做完 TERMUX_DEPLOYMENT.md 裡 Step 3–9（裝套件、clone repo、寫 .env、
# 設開機腳本）。裝 2 個 APK（Termux + Termux:Boot）跟以下這些 GUI 操作還是要手動做，
# 沒辦法從腳本裡代勞：
#   1. 打開 Termux:Boot app 一次
#   2. Termux + Termux:Boot 都加「電池最佳化排除清單」
#   3. 設定 → 螢幕逾時 → 永不
#   4. 重開機驗證

set -e

REPO_DIR="$HOME/persona-rfid-forwarder"
FORWARDER_DIR="$REPO_DIR"
BOOT_SCRIPT_URL="https://raw.githubusercontent.com/persona99ost-dev/persona-rfid-forwarder/main/termux-boot.sh"

echo "==> [1/6] 更新 Termux 套件（可能要 1-2 分鐘）"
# v1.58.12 — 加 --force-confdef/--force-confnew：真機測試時卡在 dpkg 設定檔衝突互動問答
# （例如升級 openssl 時問要不要覆蓋 openssl.cnf），-y 只會自動回答「要不要繼續升級」，
# 不會自動回答 dpkg 自己另外問的設定檔衝突，腳本會卡住等人手動選。
#
# v1.58.13 — 光加上面那個還不夠：另一台裝置真機測試時，pkg upgrade 完全沒跳出設定檔
# 問答，卻只挑了 curl/libcurl1/libngtcp2 升級（同一批還有 71 個套件沒動），curl 需要的
# 新版 openssl 沒有一起升級，一樣壞掉（CANNOT LINK EXECUTABLE ... SSL_set_quic_tls_
# transport_params）。可見這個症狀不是只在「dpkg 問設定檔」那個情境才會發生，
# apt/pkg 自己判斷「可以升級」的子集合就可能不包含 openssl，是更根本的版本不同步問題。
# 修法：upgrade 完之後，明確再裝一次 openssl（不管 upgrade 有沒有動到它，都強制對齊到
# 最新版），不要只靠 pkg upgrade 自己決定要不要升級這個關鍵依賴。
pkg update -y && pkg upgrade -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confnew"
pkg install -y openssl

echo "==> [2/6] 安裝 python / git / nano / openssh"
pkg install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confnew" python git nano openssh

echo "==> [3/6] 取得 forwarder 程式碼"
if [ -d "$REPO_DIR/.git" ]; then
  echo "    已經 clone 過，改用 git pull 更新"
  cd "$REPO_DIR" && git pull
else
  git clone https://github.com/persona99ost-dev/persona-rfid-forwarder.git "$REPO_DIR"
fi

cd "$FORWARDER_DIR"
pip install -r requirements.txt

echo "==> [4/6] 設定 .env（現在要問你 3 個值，跟資訊組長/雲端後台核對）"
if [ -f .env ]; then
  echo "    偵測到已有 .env，是否要覆蓋重填？(y/N)"
  read -r OVERWRITE
  if [ "$OVERWRITE" != "y" ] && [ "$OVERWRITE" != "Y" ]; then
    echo "    保留現有 .env，跳過這步"
  else
    rm -f .env
  fi
fi

if [ ! -f .env ]; then
  cp .env.example .env
  echo -n "READER_HOST（reader 的區網 IP，例 192.168.3.35）： "
  read -r READER_HOST_VAL
  echo -n "READER_UID（雲端 rfid_readers 表的 uid，例 school-a-cart-1）： "
  read -r READER_UID_VAL
  echo -n "READER_SECRET（雲端對應的 32 字元亂數密鑰）： "
  read -r READER_SECRET_VAL

  sed -i "s#^READER_HOST=.*#READER_HOST=${READER_HOST_VAL}#" .env
  sed -i "s#^READER_UID=.*#READER_UID=${READER_UID_VAL}#" .env
  sed -i "s#^READER_SECRET=.*#READER_SECRET=${READER_SECRET_VAL}#" .env
  echo "    已寫入 .env（其餘欄位維持預設值，要調整可自己 nano .env）"
fi

echo "==> [5/6] 設定開機自動啟動（Termux:Boot）"
mkdir -p "$HOME/.termux/boot"
curl -fsSL "$BOOT_SCRIPT_URL" -o "$HOME/.termux/boot/start-rfid-forwarder.sh"
chmod +x "$HOME/.termux/boot/start-rfid-forwarder.sh"

echo "==> [6/6] 手動測試一次（Ctrl+C 可隨時停止）"
echo "    3 秒後開始跑 forwarder.py，看到 'report ok: seen=...' 代表連線正常"
sleep 3
set -a
. ./.env
set +a
python forwarder.py &
FORWARDER_PID=$!
sleep 8
kill "$FORWARDER_PID" 2>/dev/null || true

cat <<'EOF'

============================================================
自動化的部分做完了！剩下這幾步一定要手動做（Termux 腳本沒辦法代勞）：

  1. 打開「Termux:Boot」app 一次（畫面空白正常，開完直接關掉）
  2. Android 設定 → 應用程式 → Termux → 電池 → 不要最佳化
     同樣的步驟對 Termux:Boot 也做一次
  3. Android 設定 → 螢幕 → 螢幕逾時 → 永不
  4. 重新開機，等 1-2 分鐘後回 Termux 打：
       tail -20 ~/rfid-forwarder.log
     看到跟剛剛手動測試一樣的輸出 = 開機自啟成功 ✅

做完這 4 步之後，照 TERMUX_DEPLOYMENT.md 的「24 小時穩定性測試」章節
放著跑一整晚再出貨。
============================================================
EOF
