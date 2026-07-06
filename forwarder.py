#!/usr/bin/env python3
"""
WS-RFIDALL-8 RFID Forwarder v2 (HTTP polling)
For: 智慧平板借還系統 (Persona Taiwan 充電車防盜模組 v1.36)

協定（實測 2026-06-17 逆向工程確認）：
  Reader 在 http://<reader-ip>:8080/webpage6.txt 跑 HTTP server
  - 啟動掃描：POST body = "ORSIN=AT+0001-Scan:1&"
  - 輪詢狀態：POST body = "GETSTA&"
  - Response = JSONP: settingsCallback({...,"ORMEG":"+EPC+...:EPC_HEX:00000\n..."})
  - 從 ORMEG 欄位用正規式抓 EPC

雲端對接：
  POST <api_url>/api/rfid/scan
  Header: Authorization: Bearer <reader_secret>
  Body: { readerUid, seenTags[] }

部署：Termux on 21.5" Android Kiosk 或 Raspberry Pi
詳見 README.md 與 SETUP_GUIDE.md
"""

from __future__ import annotations
import logging
import os
import re
import sys
import time
from typing import Optional

import requests

# ──────────── 設定（讀取環境變數） ────────────

READER_HOST = os.environ.get("READER_HOST", "192.168.1.10")
READER_PORT = int(os.environ.get("READER_PORT", "8080"))
READER_DEVICE_ID = os.environ.get("READER_DEVICE_ID", "0001")  # AT command 用的 4 位 ID

# 必填：雲端註冊的 reader 識別 + secret（從 rfid_readers 表取得）
READER_UID = os.environ.get("READER_UID", "")
READER_SECRET = os.environ.get("READER_SECRET", "")

API_URL = os.environ.get(
    "API_URL",
    "https://persona-tablet-loan-system.vercel.app/api/rfid/scan",
)

SCAN_POLL_INTERVAL_SEC = float(os.environ.get("SCAN_POLL_INTERVAL_SEC", "2"))
REPORT_INTERVAL_SEC = float(os.environ.get("REPORT_INTERVAL_SEC", "10"))
TAG_TTL_SEC = float(os.environ.get("TAG_TTL_SEC", "20"))
LOG_LEVEL = os.environ.get("LOG_LEVEL", "INFO").upper()

READER_URL = f"http://{READER_HOST}:{READER_PORT}/webpage6.txt"

# ──────────── 正規式 ────────────
#
# Reader 推送 EPC 在 ORMEG 欄位內：
#   "ORMEG":"+EPC+0001-00000000000000:E20020197704022516917268:00000\n+EPC+..."
#                                       ^^^^^^^^^^^^^^^^^^^^^^^^
#                                       EPC hex (24 字元)

ORMEG_RE = re.compile(r'"ORMEG":"((?:[^"\\]|\\.)*)"')
EPC_LINE_RE = re.compile(
    r"\+EPC\+\d{4}-[0-9A-F]+:([0-9A-F]+):\d+",
    re.IGNORECASE,
)


# ──────────── Reader 通訊 ────────────


def reader_post(body: str, timeout: float = 5.0) -> Optional[str]:
    """POST x-www-form-urlencoded 到 reader webpage6.txt。"""
    try:
        r = requests.post(
            READER_URL,
            data=body,
            headers={"Content-Type": "application/x-www-form-urlencoded"},
            timeout=timeout,
        )
        if r.ok:
            return r.text
        logging.warning("reader %s -> HTTP %d %s", body[:40], r.status_code, r.text[:200])
        return None
    except requests.RequestException as e:
        logging.error("reader %s failed: %s", body[:40], e)
        return None


def init_reader() -> bool:
    """啟動 reader 連續掃描。送 AT+xxxx-Scan:1 透過 ORSIN。"""
    cmd = f"ORSIN=AT+{READER_DEVICE_ID}-Scan:1&"
    logging.info("Init reader: %s", cmd)
    resp = reader_post(cmd)
    if resp is None:
        return False
    logging.debug("Init response: %s", resp[:200])
    return True


def stop_reader() -> None:
    """停止 reader 掃描（cleanup 時用）。"""
    cmd = f"ORSIN=AT+{READER_DEVICE_ID}-Scan:0&"
    logging.info("Stopping reader: %s", cmd)
    reader_post(cmd, timeout=3.0)


def poll_epcs() -> Optional[list[str]]:
    """輪詢 reader 拿目前的 EPC 列表。回 None 代表通訊失敗。

    Reader 回應有兩種格式（v1.36.3.1 實測確認）：
      A. 在 scan 中 → 直接回 raw text：
         +EPC+0001-00000000000000:E200001D...:00000
      B. 未啟動 scan → 回 JSONP settings snapshot：
         settingsCallback({...,"ORMEG":"",...})

    兼容處理：先直接從 response 抓 EPC，沒抓到再試 ORMEG 欄位（fallback）。
    """
    resp = reader_post("GETSTA&")
    if resp is None:
        return None

    # 主路徑：直接從 response 抓（reader 在 scan 時的格式）
    epcs = EPC_LINE_RE.findall(resp)

    # Fallback：從 JSONP 的 ORMEG 欄位解（reader 回 settings 時）
    if not epcs:
        m = ORMEG_RE.search(resp)
        if m:
            ormeg = m.group(1).replace("\\n", "\n").replace("\\r", "\r")
            epcs = EPC_LINE_RE.findall(ormeg)

    return [epc.upper() for epc in epcs]


# ──────────── Tag tracker ────────────


class TagTracker:
    """記錄每張 tag 最後看到的時間，匯總時取 TTL 內出現過的。"""

    def __init__(self, ttl_sec: float) -> None:
        self._ttl_sec = ttl_sec
        self._last_seen: dict[str, float] = {}

    def touch_many(self, epcs: list[str]) -> None:
        now = time.time()
        for epc in epcs:
            self._last_seen[epc] = now

    def snapshot(self) -> list[str]:
        cutoff = time.time() - self._ttl_sec
        # 順手清掉太舊的（>3 倍 TTL）
        old_cutoff = time.time() - self._ttl_sec * 3
        for epc in list(self._last_seen.keys()):
            if self._last_seen[epc] < old_cutoff:
                del self._last_seen[epc]
        return [epc for epc, ts in self._last_seen.items() if ts >= cutoff]


# ──────────── 雲端上報 ────────────


def report_to_cloud(session: requests.Session, seen_tags: list[str]) -> None:
    """POST 雲端 /api/rfid/scan，附 Bearer secret。"""
    try:
        resp = session.post(
            API_URL,
            json={"readerUid": READER_UID, "seenTags": seen_tags},
            headers={
                "Authorization": f"Bearer {READER_SECRET}",
                "Content-Type": "application/json",
            },
            timeout=10,
        )
        if resp.ok:
            data = resp.json()
            mode = data.get("mode", "?")
            if mode == "basic":
                legally_borrowed = data.get("legallyBorrowed", False)
                borrower = data.get("borrowerClass") or "?"
                if legally_borrowed:
                    logging.info(
                        "report basic: cart_present=%s seen=%d missing=%d "
                        "(LEGALLY BORROWED by %s — no alarm)",
                        data.get("cartPresent"),
                        data.get("seen", 0),
                        data.get("missing", 0),
                        borrower,
                    )
                else:
                    logging.info(
                        "report basic: cart_present=%s seen=%d missing=%d alarm=%s",
                        data.get("cartPresent"),
                        data.get("seen", 0),
                        data.get("missing", 0),
                        data.get("alarmTriggered", False),
                    )
            else:
                logging.info(
                    "report premium: expected=%s seen=%d missing=%d alarm=%s",
                    data.get("expected", "?"),
                    data.get("seen", 0),
                    data.get("missing", 0),
                    data.get("alarmTriggered", False),
                )
        else:
            logging.warning("report HTTP %d: %s", resp.status_code, resp.text[:200])
    except requests.RequestException as e:
        logging.error("report failed: %s", e)


# ──────────── main ────────────


def main() -> int:
    logging.basicConfig(
        level=getattr(logging, LOG_LEVEL, logging.INFO),
        format="%(asctime)s [%(levelname)s] %(message)s",
    )

    if not READER_UID or not READER_SECRET:
        logging.error(
            "READER_UID / READER_SECRET 未設定。請從 rfid_readers 表取得後填 .env"
        )
        return 1

    logging.info(
        "Starting forwarder v2: reader=%s api=%s poll=%.1fs report=%.1fs ttl=%.1fs",
        READER_URL, API_URL, SCAN_POLL_INTERVAL_SEC, REPORT_INTERVAL_SEC, TAG_TTL_SEC,
    )

    tracker = TagTracker(TAG_TTL_SEC)
    session = requests.Session()

    # 啟動 reader（重試直到成功）
    while not init_reader():
        logging.error("reader init failed, retry in 10s")
        time.sleep(10)

    last_report = 0.0

    try:
        while True:
            epcs = poll_epcs()
            if epcs is None:
                # 通訊失敗 → 3 秒後重試 + 重新 init
                logging.warning("reader poll failed, re-initializing in 3s")
                time.sleep(3)
                init_reader()
                continue

            if epcs:
                tracker.touch_many(epcs)
                logging.debug("poll: %d tags %s", len(epcs), epcs)

            now = time.time()
            if now - last_report >= REPORT_INTERVAL_SEC:
                seen_tags = tracker.snapshot()
                report_to_cloud(session, seen_tags)
                last_report = now

            time.sleep(SCAN_POLL_INTERVAL_SEC)
    except KeyboardInterrupt:
        logging.info("Shutting down…")
        stop_reader()
        return 0


if __name__ == "__main__":
    sys.exit(main())
