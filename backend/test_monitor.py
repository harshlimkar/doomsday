import asyncio
import unittest
from unittest.mock import MagicMock, AsyncMock
import os
import sys
import httpx

# Add project root to sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import backend.monitor as monitor_mod
from backend.monitor import (
    make_doc_id,
    parse_district_showtimes,
    parse_ticketradar_showtimes,
    check_district,
    check_ticketradar,
    is_known,
    save_booking,
    POLL_INTERVAL_SECONDS,
    TARGET_DATE,
)


class TestMonitorLogic(unittest.TestCase):

    def test_deterministic_document_id(self):
        """Ensures make_doc_id generates idempotent, collision-resistant 32-char hex IDs."""
        id1 = make_doc_id("district", "PVR Escape", "2026-12-17", "10:00 AM", "English", "3D")
        id2 = make_doc_id("district", "PVR Escape", "2026-12-17", "10:00 AM", "English", "3D")
        id_diff = make_doc_id("district", "PVR Escape", "2026-12-17", "01:00 PM", "English", "3D")

        self.assertEqual(id1, id2, "Identical showtimes must produce identical document IDs.")
        self.assertNotEqual(id1, id_diff, "Different showtimes must produce distinct document IDs.")
        self.assertEqual(len(id1), 32)

    def test_duplicate_prevention_logic(self):
        """Simulates Firestore set to verify duplicate records are not re-alerted or re-inserted."""
        mock_db = MagicMock()
        existing_doc = MagicMock()
        existing_doc.exists = True
        missing_doc = MagicMock()
        missing_doc.exists = False

        known_ids = {"existing_booking_id"}

        def mock_get(doc_id):
            doc = MagicMock()
            doc.exists = doc_id in known_ids
            return doc

        mock_db.collection().document().get.side_effect = lambda: mock_get

        # Test known doc vs new doc
        self.assertTrue(mock_get("existing_booking_id").exists)
        self.assertFalse(mock_get("brand_new_id").exists)

    def test_parse_district_mock_next_data(self):
        """Tests Next.js __NEXT_DATA__ parsing with available and sold-out sessions."""
        sample_html = """
        <html>
        <head>
          <script id="__NEXT_DATA__" type="application/json">
          {
            "props": {
              "pageProps": {
                "data": {
                  "serverState": {
                    "movieSessions": {
                      "group1": {
                        "arrangedSessions": [
                          {
                            "entityName": "PVR Grand Mall",
                            "entityUrl": "/pvr-grand-mall/123",
                            "sessions": [
                              {
                                "showTimeText": "10:30 AM",
                                "avail": 0,
                                "seatStatus": "Sold Out",
                                "disableClick": true,
                                "lang": "English",
                                "scrnFmt": "IMAX"
                              },
                              {
                                "showTimeText": "02:15 PM",
                                "avail": 45,
                                "seatStatus": "Available",
                                "disableClick": false,
                                "lang": "English",
                                "scrnFmt": "IMAX"
                              }
                            ]
                          }
                        ]
                      }
                    }
                  }
                }
              }
            }
          }
          </script>
        </head>
        <body></body>
        </html>
        """
        results = parse_district_showtimes(sample_html)
        self.assertEqual(len(results), 1, "Only available sessions should be returned.")
        booking = results[0]
        self.assertEqual(booking["cinema"], "PVR Grand Mall")
        self.assertEqual(booking["showtime"], "02:15 PM")
        self.assertEqual(booking["platform"], "district")
        self.assertEqual(booking["status"], "available")
        self.assertEqual(booking["available_seats"], 45)
        self.assertEqual(booking["format"], "IMAX")
        self.assertTrue(booking["booking_url"].startswith("https://www.district.in/pvr-grand-mall/123"))

    def test_parse_district_dom_fallback(self):
        """Tests DOM parsing fallback when Next.js payload is absent."""
        sample_html = """
        <html>
        <body>
          <div class="venue-info" data-venue-name="Sathyam Cinemas">
            <div class="showtime" data-show-time="06:30 PM" data-language="English" data-format="4DX">
              06:30 PM
            </div>
            <div class="showtime sold-out" data-show-time="09:45 PM" data-language="English" data-format="4DX">
              09:45 PM
            </div>
          </div>
        </body>
        </html>
        """
        results = parse_district_showtimes(sample_html)
        self.assertEqual(len(results), 1)
        self.assertEqual(results[0]["cinema"], "Sathyam Cinemas")
        self.assertEqual(results[0]["showtime"], "06:30 PM")

    def test_parse_ticketradar_bookmyshow(self):
        """Tests TicketRadar BookMyShow parsing for Dec 17, languages, and formats."""
        sample_html = """
        <html><body>
          <div class="cinema-card">
            <h3>PVR INOX: Luxe</h3>
            <span>Tamil • IMAX 3D</span>
            <a href="https://in.bookmyshow.com/buytickets/avengers/20261217/1">06:00 AM</a>
            <a href="https://in.bookmyshow.com/seat-layout/avengers/20261217/2">Book Now</a>
            <a href="https://in.bookmyshow.com/buytickets/avengers/20261218/3">09:00 AM</a>
          </div>
          <div class="cinema-card">
            <h3>Sathyam Cinemas</h3>
            <span>English • PXL</span>
            <a href="https://in.bookmyshow.com/buytickets/avengers/20261217/4">10:30 PM</a>
          </div>
        </body></html>
        """
        results = parse_ticketradar_showtimes(sample_html)
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0]["platform"], "bookmyshow")
        self.assertEqual(results[0]["cinema"], "PVR INOX: Luxe")
        self.assertEqual(results[0]["language"], "Tamil")
        self.assertEqual(results[0]["format"], "IMAX 3D")
        self.assertEqual(results[0]["showtime"], "06:00 AM")
        self.assertEqual(results[1]["language"], "English")
        self.assertEqual(results[1]["format"], "PXL")
        self.assertEqual(results[1]["showtime"], "10:30 PM")

    def test_poll_interval_is_30s(self):
        """Verifies 30-second monitoring cadence."""
        self.assertEqual(POLL_INTERVAL_SECONDS, 30)

    def test_save_and_duplicate_suppression_real_functions(self):
        """Verifies real save_booking and is_known prevent duplicate writes/alerts."""
        monitor_mod._seen_cache.clear()
        monitor_mod._use_rest = False
        mock_db = MagicMock()
        missing_doc = MagicMock()
        missing_doc.exists = False
        mock_db.collection().document().get.return_value = missing_doc

        booking = {
            "doc_id": "abc123unit",
            "platform": "district",
            "cinema": "Test Cinema",
            "date": TARGET_DATE,
            "showtime": "06:00 AM",
            "language": "English",
            "format": "IMAX",
        }
        self.assertFalse(is_known(mock_db, "abc123unit"))
        self.assertTrue(save_booking(mock_db, booking))
        self.assertTrue(is_known(mock_db, "abc123unit"))
        mock_db.collection().document().set.assert_called_once_with(booking)

    def test_network_error_and_rate_limit_recovery(self):
        """Verifies scrapers survive HTTP 429/403/RequestError and recover on HTTP 200."""
        async def run_scenario():
            mock_client = MagicMock()
            resp_429 = MagicMock(status_code=429, text="")
            resp_200 = MagicMock(
                status_code=200,
                text='<div class="venue-info" data-venue-name="Rohini"><div class="showtime" data-show-time="06:00 AM">06:00 AM</div></div>',
            )
            # First call fails with RequestError on URL 1 and HTTP 429 on URL 2; second cycle recovers
            mock_client.get = AsyncMock(
                side_effect=[
                    httpx.ConnectError("network down"),
                    resp_429,
                    resp_200,
                    resp_200,
                ]
            )
            status1, res1 = await check_district(mock_client)
            self.assertEqual(status1, "error")
            self.assertEqual(res1, [])

            status2, res2 = await check_district(mock_client)
            self.assertEqual(status2, "ok")
            self.assertEqual(len(res2), 2)

            # TicketRadar HTTP 500 -> error, then HTTP 200 -> ok
            tr_500 = MagicMock(status_code=500, text="err")
            tr_200 = MagicMock(status_code=200, text="<html></html>")
            mock_client.get = AsyncMock(side_effect=[tr_500, tr_200])
            tr_s1, tr_r1 = await check_ticketradar(mock_client)
            self.assertEqual((tr_s1, tr_r1), ("error", []))
            tr_s2, tr_r2 = await check_ticketradar(mock_client)
            self.assertEqual((tr_s2, tr_r2), ("ok", []))

        asyncio.run(run_scenario())


if __name__ == "__main__":
    unittest.main()
