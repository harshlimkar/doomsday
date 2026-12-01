"""
Sync script: Scrapes both District.in and TicketRadar (BookMyShow aggregator)
for Avengers: Doomsday in Chennai (2026-12-17) and pushes available showtimes
to Firestore in project avengers-doomsday-mcu.
"""

import os
import hashlib
import json
import logging
import shutil
import subprocess
import time
from datetime import datetime, timezone
import httpx
from bs4 import BeautifulSoup

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
log = logging.getLogger(__name__)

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
TARGET_DATE = "2026-12-17"
HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "en-IN,en;q=0.9",
}


def make_doc_id(platform: str, cinema: str, date: str, showtime: str, language: str, fmt: str) -> str:
    raw = f"{platform}|{cinema}|{date}|{showtime}|{language}|{fmt}"
    return hashlib.sha256(raw.encode()).hexdigest()[:32]


def _refresh_firebase_cli_token() -> None:
    """Invoke `firebase projects:list` to refresh the cached OAuth access token."""
    fb_cmd = shutil.which("firebase") or shutil.which("firebase.cmd")
    if not fb_cmd:
        return
    try:
        log.info("Firebase CLI OAuth token expired/missing; refreshing via Firebase CLI...")
        subprocess.run(
            [fb_cmd, "projects:list"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=25,
            check=False,
        )
    except Exception as e:
        log.warning("Could not refresh Firebase CLI token automatically: %s", e)


def get_token(force_refresh: bool = False) -> str:
    # 0. Local Service Account JSON (never expires like CLI OAuth)
    sa_candidates = [
        os.environ.get("GOOGLE_APPLICATION_CREDENTIALS", ""),
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "serviceAccountKey.json"),
        "serviceAccountKey.json",
    ]
    for sa_path in sa_candidates:
        if sa_path and os.path.exists(sa_path):
            try:
                from firebase_admin import credentials
                cred = credentials.Certificate(sa_path)
                return cred.get_access_token().access_token
            except Exception as e:
                log.warning("Service account token fetch failed (%s): %s", sa_path, e)

    # 1. Environment variable (e.g. CI/CD or cloud runner)
    env_token = os.environ.get("FIREBASE_ACCESS_TOKEN") or os.environ.get("FIREBASE_TOKEN")
    if env_token:
        return env_token.strip()

    # 2. Configstore file path (cross-platform)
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
                    _refresh_firebase_cli_token()
                    with open(path, "r", encoding="utf-8") as f:
                        cfg = json.load(f)
                    tok = cfg.get("tokens", {}).get("access_token")
                if tok:
                    return tok
            except Exception:
                pass
    return ""


def scrape_district(client: httpx.Client) -> list[dict]:
    log.info("Scraping District.in (English & Tamil)...")
    results = []
    for url in DISTRICT_URLS:
        try:
            r = client.get(url)
            r.raise_for_status()
        except Exception as e:
            log.error("District fetch error for %s: %s", url, e)
            continue

        soup = BeautifulSoup(r.text, "html.parser")
        tag = soup.find("script", id="__NEXT_DATA__")
        if not tag or not tag.string:
            continue

        data = json.loads(tag.string)
        sessions_dict = (
            data.get("props", {})
            .get("pageProps", {})
            .get("data", {})
            .get("serverState", {})
            .get("movieSessions", {})
        )

        for _, group in sessions_dict.items():
            for cinema in group.get("arrangedSessions", []):
                cinema_name = cinema.get("data", {}).get("name") or cinema.get("entityName") or "Unknown Cinema"
                url_slug = cinema.get("entityUrl", "")
                booking_url = f"https://www.district.in{url_slug}" if url_slug else url

                for s in cinema.get("sessions", []):
                    avail = s.get("avail", 0)
                    seat_status = s.get("seatStatus", "")
                    disabled = s.get("disableClick", True)

                    if (avail > 0 or not disabled) and seat_status not in ["Sold Out", "Housefull"]:
                        showtime = s.get("showTimeText") or s.get("showTimeLocal", "Unknown")
                        lang = s.get("lang") or "English"
                        fmt = s.get("scrnFmt") or "2D"
                        doc_id = make_doc_id("district", cinema_name, TARGET_DATE, showtime, lang, fmt)

                        results.append({
                            "doc_id": doc_id,
                            "platform": "district",
                            "cinema": cinema_name,
                            "date": TARGET_DATE,
                            "showtime": showtime,
                            "language": lang,
                            "format": fmt,
                            "status": "available",
                            "available_seats": avail,
                            "seat_status": seat_status,
                            "booking_url": booking_url,
                            "detected_at": datetime.now(timezone.utc).isoformat(),
                        })
    log.info("District: found %d available shows across all formats", len(results))
    return results


def scrape_ticketradar(client: httpx.Client) -> list[dict]:
    log.info("Scraping TicketRadar (BookMyShow feeds)...")
    try:
        r = client.get(TICKETRADAR_URL)
        r.raise_for_status()
    except Exception as e:
        log.error("TicketRadar fetch error: %s", e)
        return []

    soup = BeautifulSoup(r.text, "html.parser")
    results = []
    for h3 in soup.find_all("h3"):
        cinema = h3.get_text(strip=True)
        card = h3.find_parent()
        if not card:
            continue

        for a in card.find_all("a"):
            href = a.get("href", "")
            if "20261217" in href and ("seat-layout" in href or "buytickets" in href):
                showtime = a.get_text(strip=True)
                if not showtime or showtime.lower().startswith("book"):
                    continue

                card_text = " ".join(card.stripped_strings).lower()
                lang = "Tamil" if "tamil" in card_text else "English"
                fmt = "IMAX 3D" if "imax" in card_text else ("PXL" if "pxl" in card_text else "3D")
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
                    "available_seats": 0,
                    "seat_status": "Available",
                    "booking_url": href,
                    "detected_at": datetime.now(timezone.utc).isoformat(),
                })

    log.info("TicketRadar: found %d BookMyShow shows for Dec 17", len(results))
    return results


def push_to_firestore(bookings: list[dict]):
    token = get_token()
    base_url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents"
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }

    with httpx.Client(timeout=25.0, headers=headers) as client:
        # 1. Update monitor status
        now_iso = datetime.now(timezone.utc).isoformat()
        status_body = {
            "fields": {
                "running": {"booleanValue": True},
                "district": {"stringValue": "ok"},
                "bookmyshow": {"stringValue": "ok (via TicketRadar)"},
                "ticketradar": {"stringValue": "ok"},
                "last_checked": {"stringValue": now_iso},
                "total_available_shows": {"integerValue": str(len(bookings))},
            }
        }
        res_status = client.patch(f"{base_url}/monitor_status/current", json=status_body)
        log.info("Updated monitor_status/current -> HTTP %d", res_status.status_code)

        # 2. Push bookings with deterministic IDs
        saved = 0
        for b in bookings:
            doc_id = b["doc_id"]
            fields = {
                "doc_id": {"stringValue": doc_id},
                "platform": {"stringValue": b["platform"]},
                "cinema": {"stringValue": b["cinema"]},
                "date": {"stringValue": b["date"]},
                "showtime": {"stringValue": b["showtime"]},
                "language": {"stringValue": b["language"]},
                "format": {"stringValue": b["format"]},
                "status": {"stringValue": b["status"]},
                "available_seats": {"integerValue": str(b.get("available_seats", 0))},
                "seat_status": {"stringValue": b.get("seat_status", "Available")},
                "booking_url": {"stringValue": b["booking_url"]},
                "detected_at": {"stringValue": b["detected_at"]},
            }
            url = f"{base_url}/bookings/{doc_id}"
            r = client.patch(url, json={"fields": fields})
            if r.status_code in (200, 201):
                saved += 1
            else:
                log.error("Failed to save %s: HTTP %d", doc_id, r.status_code)

        log.info("Successfully pushed %d bookings to Firestore!", saved)


if __name__ == "__main__":
    with httpx.Client(timeout=25.0, headers=HEADERS, follow_redirects=True) as client:
        b1 = scrape_district(client)
        b2 = scrape_ticketradar(client)

    all_bookings = b1 + b2
    log.info("Total shows collected from District & TicketRadar: %d", len(all_bookings))
    if all_bookings:
        push_to_firestore(all_bookings)
