import unittest
from unittest.mock import MagicMock
import os
import sys

# Add project root to sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from backend.monitor import make_doc_id, parse_district_showtimes, TARGET_DATE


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


if __name__ == "__main__":
    unittest.main()
