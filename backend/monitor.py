"""
Doomsday Watch – Ticket Availability Monitor
Monitors District.in for Avengers: Doomsday in Chennai on 17 Dec 2026.
Runs on a 60-second loop. Stores new availability in Firestore and sends FCM.

BookMyShow: NOT monitored – no authorized public API/feed available.
  Scraping or automated access to BMS is not permitted without written approval.
"""

import asyncio
import base64
import hashlib
import json
import logging
import os
import shutil
import subprocess
import time
from datetime import datetime, timezone
from typing import Optional

import httpx
from bs4 import BeautifulSoup
from google.cloud import firestore
import firebase_admin
from firebase_admin import credentials, messaging, firestore as fb_firestore

# ── Logging ──────────────────────────────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
)
log = logging.getLogger(__name__)

# ── Config ────────────────────────────────────────────────────────────────────
PROJECT_ID = os.environ.get("FIREBASE_PROJECT_ID", "avengers-doomsday-mcu")
DISTRICT_URL_EN = os.environ.get(
    "DISTRICT_URL_EN",
    "https://www.district.in/movies/avengers-doomsday-movie-tickets-in-chennai-MV176735?frmtid=Mm5dpqTqJz&fromdate=2026-12-17",
)
DISTRICT_URL_TA = os.environ.get(
    "DISTRICT_URL_TA",
    "https://www.district.in/movies/avengers-doomsday-movie-tickets-in-chennai-MV176735?frmtid=chjP5dFQh1&fromdate=2026-12-17",
)
DISTRICT_URLS = [DISTRICT_URL_EN, DISTRICT_URL_TA]
DISTRICT_URL = DISTRICT_URLS[0]
TICKETRADAR_URL = os.environ.get("TICKETRADAR_URL", "https://ticketradar.in/f/avengers-doomsday/chennai")
POLL_INTERVAL_SECONDS = 30          # Only poll every 30 s
TARGET_DATE = "2026-12-17"
FIRESTORE_COLLECTION = "bookings"
FCM_TOPIC = "doomsday_watch"        # App subscribes to this topic

# ── Firebase init ─────────────────────────────────────────────────────────────
# Supports 3 environments seamlessly:
# 1. Local CLI OAuth (Windows / Mac development with Firebase CLI login)
# 2. Local service account JSON (via GOOGLE_APPLICATION_CREDENTIALS / serviceAccountKey.json)
# 3. Google Cloud VM Service Account (IAM metadata server / Docker in Cloud)
SERVICE_ACCOUNT_FILE = os.environ.get(
    "GOOGLE_APPLICATION_CREDENTIALS",
    "serviceAccountKey.json",
)

_fb_app: Optional[firebase_admin.App] = None
_use_rest: bool = False
_auth_mode: str = "unauthenticated"

def _refresh_cli_token() -> None:
    fb_cmd = shutil.which("firebase") or shutil.which("firebase.cmd")
    if not fb_cmd:
        return
    try:
        subprocess.run(
            [fb_cmd, "projects:list"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=25,
            check=False,
        )
    except Exception:
        pass

def get_cli_token(force_refresh: bool = False) -> str:
    env_token = os.environ.get("FIREBASE_ACCESS_TOKEN") or os.environ.get("FIREBASE_TOKEN")
    if env_token:
        return env_token.strip()
    cfg_paths = [
        os.path.expanduser("~/.config/configstore/firebase-tools.json"),
        os.path.join(os.environ.get("APPDATA", ""), "configstore", "firebase-tools.json"),
        "C:/Users/harsh/.config/configstore/firebase-tools.json",
    ]
    for path in cfg_paths:
        if path and os.path.exists(path):
            try:
                with open(path, "r", encoding="utf-8") as f:
                    cfg = json.load(f)
                tokens = cfg.get("tokens", {})
                tok = tokens.get("access_token")
                expires_at = tokens.get("expires_at", 0)
                is_expired = bool(expires_at and (time.time() * 1000) >= (expires_at - 60_000))
                if force_refresh or is_expired or not tok:
                    _refresh_cli_token()
                    with open(path, "r", encoding="utf-8") as f:
                        cfg = json.load(f)
                    tok = cfg.get("tokens", {}).get("access_token")
                if tok:
                    return tok
            except Exception:
                pass
    return ""

def _parse_service_account_env() -> Optional[dict]:
    raw = (
        os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON")
        or os.environ.get("SERVICE_ACCOUNT_JSON")
        or os.environ.get("FIREBASE_SERVICE_ACCOUNT_BASE64")
        or ""
    ).strip()
    if not raw:
        return None
    if not raw.startswith("{"):
        try:
            raw = base64.b64decode(raw).decode("utf-8")
        except Exception:
            pass
    sa_dict = json.loads(raw)
    if "private_key" in sa_dict and isinstance(sa_dict["private_key"], str):
        sa_dict["private_key"] = sa_dict["private_key"].replace("\\n", "\n")
    return sa_dict

def _resolve_service_account_file() -> Optional[str]:
    candidates = [
        SERVICE_ACCOUNT_FILE,
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "serviceAccountKey.json"),
    ]
    for path in candidates:
        if path and os.path.exists(path):
            return path
    return None

def init_firebase() -> Optional[firestore.Client]:
    global _fb_app, _use_rest, _auth_mode

    # 1. Direct JSON / Base64 string from environment variable (ideal for Render / Cloud hosting)
    try:
        sa_dict = _parse_service_account_env()
        if sa_dict:
            log.info("Authenticating Firebase via FIREBASE_SERVICE_ACCOUNT_JSON environment variable.")
            cred = credentials.Certificate(sa_dict)
            _fb_app = firebase_admin.initialize_app(cred)
            _auth_mode = "service_account_env"
            return fb_firestore.client()
    except Exception as e:
        log.warning("FIREBASE_SERVICE_ACCOUNT_JSON auth failed: %s", e)

    # 2. Local service account JSON file (or Render secret file)
    sa_file = _resolve_service_account_file()
    if sa_file:
        try:
            log.info("Authenticating Firebase via service account key file: %s", sa_file)
            cred = credentials.Certificate(sa_file)
            _fb_app = firebase_admin.initialize_app(cred)
            _auth_mode = "service_account_file"
            return fb_firestore.client()
        except Exception as e:
            log.warning("Service account auth failed: %s", e)

    # 3. If running in GCP Cloud VM / Cloud Run / Kubernetes (IAM metadata)
    if os.environ.get("K_SERVICE") or os.environ.get("GAE_INSTANCE") or os.environ.get("GOOGLE_CLOUD_PROJECT"):
        try:
            log.info("Attempting Application Default Credentials (GCP VM metadata)...")
            _fb_app = firebase_admin.initialize_app()
            _auth_mode = "gcp_adc"
            return fb_firestore.client()
        except Exception:
            pass

    _use_rest = True
    if get_cli_token():
        log.info("Running on local environment; using Firebase CLI OAuth token via REST engine.")
        _auth_mode = "cli_rest"
    else:
        log.error(
            "UNAUTHENTICATED: No FIREBASE_SERVICE_ACCOUNT_JSON, serviceAccountKey.json, or Firebase CLI token found! "
            "Firestore writes and FCM alerts are DISABLED until configured."
        )
        _auth_mode = "unauthenticated"
    return None


# ── Deterministic document ID ─────────────────────────────────────────────────

def make_doc_id(platform: str, cinema: str, date: str, showtime: str,
                language: str, fmt: str) -> str:
    raw = f"{platform}|{cinema}|{date}|{showtime}|{language}|{fmt}"
    return hashlib.sha256(raw.encode()).hexdigest()[:32]


# ── Firestore helpers ─────────────────────────────────────────────────────────

_seen_cache: set[str] = set()

def load_initial_seen(db: Optional[firestore.Client]) -> None:
    global _seen_cache, _use_rest
    if not _use_rest and db is not None:
        try:
            docs = db.collection(FIRESTORE_COLLECTION).stream()
            for d in docs:
                _seen_cache.add(d.id)
            log.info("Initialized seen cache with %d existing bookings from Firestore.", len(_seen_cache))
            return
        except Exception as e:
            log.warning("Firestore native client failed (%s); falling back to Firebase CLI REST engine.", e)
            _use_rest = True

    # Fallback to REST
    token = get_cli_token()
    if token:
        try:
            url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/{FIRESTORE_COLLECTION}?pageSize=300"
            headers = {"Authorization": f"Bearer {token}"}
            with httpx.Client(timeout=15.0) as client:
                res = client.get(url, headers=headers)
                if res.status_code == 200:
                    docs = res.json().get("documents", [])
                    for d in docs:
                        doc_id = d.get("name", "").split("/")[-1]
                        if doc_id:
                            _seen_cache.add(doc_id)
                    log.info("Initialized seen cache with %d existing bookings via REST.", len(_seen_cache))
                    return
        except Exception as e:
            log.warning("Could not pre-load seen cache via REST: %s", e)

def is_known(db: Optional[firestore.Client], doc_id: str) -> bool:
    if doc_id in _seen_cache:
        return True
    if _use_rest or db is None:
        token = get_cli_token()
        if token:
            try:
                url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/{FIRESTORE_COLLECTION}/{doc_id}"
                headers = {"Authorization": f"Bearer {token}"}
                with httpx.Client(timeout=10.0) as client:
                    res = client.get(url, headers=headers)
                    if res.status_code == 200:
                        _seen_cache.add(doc_id)
                        return True
            except Exception:
                pass
        return False
    else:
        try:
            doc = db.collection(FIRESTORE_COLLECTION).document(doc_id).get()
            if doc.exists:
                _seen_cache.add(doc_id)
                return True
        except Exception as e:
            log.warning("Firestore is_known lookup error for %s: %s", doc_id, e)
        return False


def save_booking(db: Optional[firestore.Client], booking: dict) -> bool:
    doc_id = booking["doc_id"]
    if _use_rest or db is None:
        token = get_cli_token()
        if not token:
            log.warning("Skipped saving booking %s (Firebase unauthenticated).", doc_id)
            _seen_cache.add(doc_id)
            return False
        try:
            url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/{FIRESTORE_COLLECTION}/{doc_id}"
            headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
            fields = {
                "doc_id": {"stringValue": doc_id},
                "platform": {"stringValue": booking.get("platform", "")},
                "cinema": {"stringValue": booking.get("cinema", "")},
                "date": {"stringValue": booking.get("date", "")},
                "showtime": {"stringValue": booking.get("showtime", "")},
                "language": {"stringValue": booking.get("language", "")},
                "format": {"stringValue": booking.get("format", "")},
                "status": {"stringValue": booking.get("status", "available")},
                "available_seats": {"integerValue": str(booking.get("available_seats", 0))},
                "booking_url": {"stringValue": booking.get("booking_url", "")},
                "detected_at": {"stringValue": booking.get("detected_at", "")},
            }
            with httpx.Client(timeout=15.0) as client:
                res = client.patch(url, json={"fields": fields}, headers=headers)
                if res.status_code not in (200, 201):
                    log.error("Failed to save booking %s via REST: HTTP %d", doc_id, res.status_code)
                    return False
        except Exception as e:
            log.error("Failed to save booking via REST: %s", e)
            return False
    else:
        try:
            db.collection(FIRESTORE_COLLECTION).document(doc_id).set(booking)
        except Exception as e:
            log.error("Failed to save booking %s to Firestore: %s", doc_id, e)
            return False
    _seen_cache.add(doc_id)
    log.info("Saved new booking: %s", doc_id)
    return True


# ── FCM notification ──────────────────────────────────────────────────────────

def send_fcm(cinema: str, showtime: str, language: str, fmt: str, booking_url: str = "") -> None:
    if _use_rest or _fb_app is None:
        token = get_cli_token()
        if not token:
            log.warning("No FCM token available for REST dispatch.")
            return
        url = f"https://fcm.googleapis.com/v1/projects/{PROJECT_ID}/messages:send"
        headers = {
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        }
        payload = {
            "message": {
                "topic": FCM_TOPIC,
                "data": {
                    "cinema": cinema,
                    "showtime": showtime,
                    "language": language,
                    "format": fmt,
                    "booking_url": booking_url or "https://doomsday-watch.web.app",
                },
                "android": {
                    "priority": "HIGH",
                },
            }
        }
        try:
            with httpx.Client(timeout=15.0) as client:
                res = client.post(url, json=payload, headers=headers)
                if res.status_code == 200:
                    log.info("FCM sent via REST: %s", res.json().get("name"))
                else:
                    log.warning("FCM REST error: %d %s", res.status_code, res.text)
        except Exception as e:
            log.error("FCM REST exception: %s", e)
    else:
        # Use data-only payload with priority='high' so Android OS delivers directly
        # to DoomsdayFirebaseMessagingService.onMessageReceived (even when phone is locked/app killed)
        message = messaging.Message(
            data={
                "cinema": cinema,
                "showtime": showtime,
                "language": language,
                "format": fmt,
                "booking_url": booking_url,
            },
            android=messaging.AndroidConfig(
                priority="high",
            ),
            topic=FCM_TOPIC,
        )
        try:
            response = messaging.send(message)
            log.info("FCM sent: %s", response)
        except Exception as e:
            log.error("FCM send exception: %s", e)


# ── District scraper ──────────────────────────────────────────────────────────

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Linux; Android 10) "
        "AppleWebKit/537.36 (KHTML, like Gecko) "
        "Chrome/120 Mobile Safari/537.36"
    ),
    "Accept-Language": "en-IN,en;q=0.9",
}


def parse_district_showtimes(html: str) -> list[dict]:
    """
    Parse District.in HTML for available showtimes on the target date.
    Supports Next.js hydration payload (__NEXT_DATA__) as well as HTML DOM fallback.
    Returns a list of booking dicts.
    """
    results = []

    # Strategy 1: Extract structured Next.js state (__NEXT_DATA__)
    try:
        soup = BeautifulSoup(html, "html.parser")
        next_data_tag = soup.find("script", id="__NEXT_DATA__")
        if next_data_tag and next_data_tag.string:
            payload = json.loads(next_data_tag.string)
            sessions_dict = (
                payload.get("props", {})
                .get("pageProps", {})
                .get("data", {})
                .get("serverState", {})
                .get("movieSessions", {})
            )
            for _, session_group in sessions_dict.items():
                arranged_cinemas = session_group.get("arrangedSessions", [])
                for cinema_data in arranged_cinemas:
                    cinema_name = cinema_data.get("data", {}).get("name") or cinema_data.get("entityName") or "Unknown Cinema"
                    cinema_url_slug = cinema_data.get("entityUrl", "")
                    cinema_booking_url = f"https://www.district.in{cinema_url_slug}" if cinema_url_slug else DISTRICT_URL

                    for s in cinema_data.get("sessions", []):
                        avail = s.get("avail", 0)
                        seat_status = s.get("seatStatus", "")
                        disabled = s.get("disableClick", True)

                        # Only process truly available shows
                        if (avail > 0 or not disabled) and seat_status not in ["Sold Out", "Housefull"]:
                            showtime = s.get("showTimeText") or s.get("showTimeLocal", "Unknown")
                            language = s.get("lang") or "English"
                            fmt = s.get("scrnFmt") or "2D"

                            doc_id = make_doc_id("district", cinema_name, TARGET_DATE, showtime, language, fmt)
                            results.append({
                                "doc_id": doc_id,
                                "platform": "district",
                                "cinema": cinema_name,
                                "date": TARGET_DATE,
                                "showtime": showtime,
                                "language": language,
                                "format": fmt,
                                "status": "available",
                                "available_seats": avail,
                                "booking_url": cinema_booking_url,
                                "detected_at": datetime.now(timezone.utc).isoformat(),
                            })
            if results:
                log.info("District: parsed %d available showtimes from __NEXT_DATA__", len(results))
                return results
    except Exception as exc:
        log.warning("District: __NEXT_DATA__ parsing failed, trying DOM fallback: %s", exc)

    # Strategy 2: Fallback to HTML DOM tags
    soup = BeautifulSoup(html, "html.parser")
    venue_blocks = soup.select("[data-venue-name], .venue-info, .theatre-block, .cinema-block")
    if not venue_blocks:
        venue_blocks = soup.select("div[class*='venue'], div[class*='theatre'], div[class*='cinema']")

    if not venue_blocks:
        log.warning("District: no venue blocks or available shows found.")
        return []

    for vblock in venue_blocks:
        cinema = (
            vblock.get("data-venue-name")
            or vblock.select_one("[class*='name'], h3, h4")
            and vblock.select_one("[class*='name'], h3, h4").get_text(strip=True)
            or "Unknown Cinema"
        )

        show_cards = vblock.select("[data-show-time], [class*='showtime'], [class*='show-time']")
        for card in show_cards:
            classes = " ".join(card.get("class", []))
            if any(x in classes.lower() for x in ["disabled", "sold-out", "soldout", "unavailable"]):
                continue

            showtime = (
                card.get("data-show-time")
                or card.get_text(strip=True)
                or "Unknown"
            )
            language = card.get("data-language", "").strip() or "English"
            fmt = card.get("data-format", "").strip() or "2D"
            booking_url = card.get("href") or card.select_one("a[href]") and card.select_one("a[href]").get("href") or DISTRICT_URL

            doc_id = make_doc_id("district", cinema, TARGET_DATE, showtime, language, fmt)
            results.append({
                "doc_id": doc_id,
                "platform": "district",
                "cinema": cinema,
                "date": TARGET_DATE,
                "showtime": showtime,
                "language": language,
                "format": fmt,
                "status": "available",
                "booking_url": booking_url,
                "detected_at": datetime.now(timezone.utc).isoformat(),
            })

    return results


async def check_district(client: httpx.AsyncClient) -> tuple[str, list[dict]]:
    """
    Returns (status_label, bookings).
    Scrapes both English and Tamil format URLs on District.in.
    """
    all_bookings: list[dict] = []
    has_ok = False
    for url in DISTRICT_URLS:
        try:
            resp = await client.get(url, headers=HEADERS, timeout=20, follow_redirects=True)
            if resp.status_code == 200:
                has_ok = True
                bookings = parse_district_showtimes(resp.text)
                all_bookings.extend(bookings)
            elif resp.status_code in (403, 429):
                log.warning("District (%s): HTTP %s – rate-limited or blocked.", url, resp.status_code)
            else:
                log.warning("District (%s): unexpected HTTP %s", url, resp.status_code)
        except httpx.RequestError as exc:
            log.error("District request error for %s: %s", url, exc)

    status_label = "ok" if has_ok else "error"
    return (status_label, all_bookings)


# ── TicketRadar Scraper (aggregates BookMyShow live showtimes) ────────────────

def parse_ticketradar_showtimes(html: str) -> list[dict]:
    """
    Parse TicketRadar page for Avengers: Doomsday Chennai Dec 17, 2026 showtimes.
    TicketRadar indexes live BookMyShow shows with direct booking links.
    """
    soup = BeautifulSoup(html, "html.parser")
    results = []

    for h3 in soup.find_all("h3"):
        cinema = h3.get_text(strip=True)
        card = h3.find_parent()
        if not card:
            continue

        for a in card.find_all("a"):
            href = a.get("href", "")
            # Target date 2026-12-17 shows
            if "20261217" in href and ("seat-layout" in href or "buytickets" in href):
                showtime = a.get_text(strip=True)
                if not showtime or showtime.lower().startswith("book"):
                    continue

                # Determine language & format from nearby tags
                details_text = " ".join(card.stripped_strings).lower()
                lang = "Tamil" if "tamil" in details_text else "English"
                fmt = "IMAX 3D" if "imax" in details_text else ("PXL" if "pxl" in details_text else "3D")

                doc_id = make_doc_id("bookmyshow", cinema, TARGET_DATE, showtime, lang, fmt)
                results.append({
                    "doc_id": doc_id,
                    "platform": "bookmyshow",
                    "cinema": cinema,
                    "date": TARGET_DATE,
                    "showtime": showtime,
                    "language": lang,
                    "format": fmt,
                    "status": "available",
                    "booking_url": href,
                    "detected_at": datetime.now(timezone.utc).isoformat(),
                })

    log.info("TicketRadar: parsed %d BookMyShow showtimes for Dec 17", len(results))
    return results


async def check_ticketradar(client: httpx.AsyncClient) -> tuple[str, list[dict]]:
    try:
        resp = await client.get(TICKETRADAR_URL, headers=HEADERS, timeout=20, follow_redirects=True)
        if resp.status_code == 200:
            bookings = parse_ticketradar_showtimes(resp.text)
            return ("ok", bookings)
        else:
            log.warning("TicketRadar: HTTP %s", resp.status_code)
            return ("error", [])
    except httpx.RequestError as exc:
        log.error("TicketRadar request error: %s", exc)
        return ("error", [])


# ── Status file (read by Flutter via Firestore) ───────────────────────────────

def update_monitor_status(
    db: Optional[firestore.Client],
    district_status: str,
    bms_status: str,
    ticketradar_status: str,
    last_checked: str,
) -> None:
    if _use_rest or db is None:
        token = get_cli_token()
        if token:
            url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/monitor_status/current"
            headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
            body = {
                "fields": {
                    "district": {"stringValue": district_status},
                    "bookmyshow": {"stringValue": bms_status},
                    "ticketradar": {"stringValue": ticketradar_status},
                    "last_checked": {"stringValue": last_checked},
                    "running": {"booleanValue": True},
                }
            }
            try:
                with httpx.Client(timeout=10.0) as client:
                    client.patch(url, json=body, headers=headers)
            except Exception:
                pass
    else:
        try:
            db.collection("monitor_status").document("current").set({
                "district": district_status,
                "bookmyshow": bms_status,
                "ticketradar": ticketradar_status,
                "last_checked": last_checked,
                "running": True,
            })
        except Exception:
            pass


# ── Health Check Server (Render & UptimeRobot keep-alive) ─────────────────────

_last_poll_status = {
    "status": "starting",
    "district": "pending",
    "ticketradar": "pending",
    "total_seen": 0,
    "last_checked": "",
}

async def handle_http_request(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
    try:
        raw_req = await asyncio.wait_for(reader.read(1024), timeout=5.0)
        is_head = raw_req.lstrip().upper().startswith(b"HEAD ")
        body = json.dumps({
            "success": True,
            "message": "Server is healthy" if _auth_mode != "unauthenticated" else "Firebase authentication required (set FIREBASE_SERVICE_ACCOUNT_JSON)",
            "service": "doomsday-monitor",
            "firebase_connected": _auth_mode != "unauthenticated",
            "firebase_auth": _auth_mode,
            "total_seen": len(_seen_cache),
            "district": _last_poll_status.get("district", "pending"),
            "ticketradar": _last_poll_status.get("ticketradar", "pending"),
            "last_checked": _last_poll_status.get("last_checked", ""),
            "timestamp": datetime.now(timezone.utc).isoformat(),
        })
        body_bytes = body.encode("utf-8")
        headers = (
            "HTTP/1.1 200 OK\r\n"
            "Content-Type: application/json\r\n"
            f"Content-Length: {len(body_bytes)}\r\n"
            "Connection: close\r\n"
            "\r\n"
        ).encode("utf-8")
        writer.write(headers if is_head else headers + body_bytes)
        await writer.drain()
    except Exception:
        pass
    finally:
        try:
            writer.close()
            await writer.wait_closed()
        except Exception:
            pass

async def start_health_server(port: int = 10000):
    try:
        server = await asyncio.start_server(handle_http_request, "0.0.0.0", port)
        log.info("Health check server listening on 0.0.0.0:%d (Ready for UptimeRobot /health)", port)
        return server
    except Exception as e:
        log.warning("Could not start health check HTTP server on port %d: %s", port, e)
        return None


# ── Main loop ─────────────────────────────────────────────────────────────────

async def run() -> None:
    port = int(os.environ.get("PORT", "10000"))
    await start_health_server(port)

    db = init_firebase()
    load_initial_seen(db)
    log.info("Doomsday Watch monitor started on 30-second polling interval.")

    async with httpx.AsyncClient() as client:
        while True:
            start = time.monotonic()
            try:
                now_iso = datetime.now(timezone.utc).isoformat()

                # 1. District.in
                district_status, district_bookings = await check_district(client)

                # 2. TicketRadar (aggregates BookMyShow live feeds)
                tr_status, tr_bookings = await check_ticketradar(client)

                all_new_bookings = district_bookings + tr_bookings
                new_found = False
                for booking in all_new_bookings:
                    doc_id = booking["doc_id"]
                    if not is_known(db, doc_id):
                        if save_booking(db, booking):
                            send_fcm(
                                booking["cinema"],
                                booking["showtime"],
                                booking["language"],
                                booking["format"],
                                booking.get("booking_url", ""),
                            )
                            new_found = True

                bms_status = "ok (via TicketRadar)" if tr_status == "ok" else "unsupported"

                update_monitor_status(db, district_status, bms_status, tr_status, now_iso)

                _last_poll_status["status"] = "healthy"
                _last_poll_status["district"] = district_status
                _last_poll_status["ticketradar"] = tr_status
                _last_poll_status["last_checked"] = now_iso
                _last_poll_status["total_seen"] = len(_seen_cache)

                elapsed = time.monotonic() - start
                sleep_for = max(0.0, POLL_INTERVAL_SECONDS - elapsed)
                log.info(
                    "Cycle done in %.1fs. District=%s TicketRadar=%s new=%s. Sleeping %.0fs.",
                    elapsed, district_status, tr_status, new_found, sleep_for,
                )
            except Exception as exc:
                log.error("Unexpected polling cycle error (will recover next cycle): %s", exc)
                elapsed = time.monotonic() - start
                sleep_for = max(0.0, POLL_INTERVAL_SECONDS - elapsed)
            await asyncio.sleep(sleep_for)


if __name__ == "__main__":
    asyncio.run(run())
