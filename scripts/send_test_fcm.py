"""
Send a real wireless test FCM alarm notification to all subscribed phones.
Runs completely over the internet (no phone USB connection required).
"""
import sys
import os
import httpx

sys.path.append(os.path.join(os.path.dirname(__file__), "..", "backend"))
from sync_to_firebase import get_token

PROJECT_ID = "avengers-doomsday-mcu"
FCM_TOPIC = "doomsday_watch"

def send_test_alert(cinema="Casino Cinemas (Pure RGB Laser)", showtime="11:00 PM", format_type="ATMOS X RGB"):
    token = get_token()
    if not token:
        print("[ERROR] Could not retrieve Firebase OAuth token.")
        return False

    url = f"https://fcm.googleapis.com/v1/projects/{PROJECT_ID}/messages:send"
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }
    payload = {
        "message": {
            "topic": FCM_TOPIC,
            "notification": {
                "title": f"🚨 [LIVE ALARM TEST] {cinema}",
                "body": f"Avengers: Doomsday • {showtime} • {format_type}",
            },
            "data": {
                "cinema": cinema,
                "showtime": showtime,
                "language": "English",
                "format": format_type,
                "booking_url": "https://doomsday-watch.web.app",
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

    with httpx.Client(timeout=15.0) as client:
        resp = client.post(url, json=payload, headers=headers)
        if resp.status_code == 200:
            print(f"[SUCCESS] FCM test sent to topic '{FCM_TOPIC}'! Message ID: {resp.json().get('name')}")
            return True
        else:
            print(f"[FAILED] HTTP {resp.status_code}: {resp.text}")
            return False

if __name__ == "__main__":
    send_test_alert()
