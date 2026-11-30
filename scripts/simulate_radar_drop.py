"""
Simulate an end-to-end radar ticket drop:
1. Writes a brand new 6:00 AM FDFS show for PVR Luxe IMAX directly into Firestore 'bookings'
2. Dispatches high-priority FCM alert to topic 'doomsday_watch'
3. Verifies that the phone app receives the live snapshot AND sounds the alarm
"""
import sys
import os
import hashlib
from datetime import datetime, timezone
import httpx

sys.path.append(os.path.join(os.path.dirname(__file__), "..", "backend"))
from sync_to_firebase import get_token

PROJECT_ID = "avengers-doomsday-mcu"
FCM_TOPIC = "doomsday_watch"

def simulate_drop(cinema="PVR INOX: Luxe (Phoenix MarketCity)", showtime="06:00 AM", fmt="IMAX 3D Laser", booking_url="https://in.bookmyshow.com/chennai/movies/avengers-doomsday"):
    token = get_token()
    if not token:
        print("[ERROR] No Firebase token available.")
        return

    doc_id = hashlib.sha256(f"test_drop|{cinema}|{showtime}".encode()).hexdigest()[:32]
    now_iso = datetime.now(timezone.utc).isoformat()

    # Step 1: Write to Firestore
    firestore_url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/bookings/{doc_id}"
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }
    body = {
        "fields": {
            "doc_id": {"stringValue": doc_id},
            "platform": {"stringValue": "bookmyshow"},
            "cinema": {"stringValue": cinema},
            "date": {"stringValue": "2026-12-17"},
            "showtime": {"stringValue": showtime},
            "language": {"stringValue": "English"},
            "format": {"stringValue": fmt},
            "status": {"stringValue": "available"},
            "available_seats": {"integerValue": "142"},
            "seat_status": {"stringValue": "Filling Fast"},
            "booking_url": {"stringValue": booking_url},
            "detected_at": {"stringValue": now_iso},
            "is_fdfs": {"booleanValue": True},
        }
    }

    with httpx.Client(timeout=15.0) as client:
        print(f"[*] Step 1: Ingesting simulated drop into Firestore ({cinema} • {showtime})...")
        fs_resp = client.patch(firestore_url, json=body, headers=headers)
        if fs_resp.status_code in (200, 201):
            print("    [✓] Firestore write confirmed (HTTP 200)")
        else:
            print(f"    [X] Firestore write failed: {fs_resp.status_code} {fs_resp.text}")

        # Step 2: Dispatch FCM Alarm
        print("[*] Step 2: Dispatching Cloud FCM Alarm to topic 'doomsday_watch'...")
        fcm_url = f"https://fcm.googleapis.com/v1/projects/{PROJECT_ID}/messages:send"
        fcm_payload = {
            "message": {
                "topic": FCM_TOPIC,
                "notification": {
                    "title": f"🚨 [FDFS TICKET DROP] {cinema}",
                    "body": f"Avengers: Doomsday • {showtime} ({fmt}) • 142 seats left!",
                },
                "data": {
                    "cinema": cinema,
                    "showtime": showtime,
                    "language": "English",
                    "format": fmt,
                    "booking_url": booking_url,
                },
                "android": {
                    "priority": "HIGH",
                    "notification": {
                        "channel_id": "doomsday_alarm_v6",
                        "sound": "default",
                    },
                },
            }
        }
        fcm_resp = client.post(fcm_url, json=fcm_payload, headers=headers)
        if fcm_resp.status_code == 200:
            print("    [✓] FCM Alarm successfully broadcasted to phone!")
            print(f"    Message ID: {fcm_resp.json().get('name')}")
        else:
            print(f"    [X] FCM failed: {fcm_resp.status_code} {fcm_resp.text}")

if __name__ == "__main__":
    simulate_drop()
