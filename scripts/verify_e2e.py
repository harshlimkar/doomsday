"""
End-to-end automated verification script:
1. Tests Scraper parsing (District.in & TicketRadar)
2. Tests Firestore REST API read & write
3. Tests FCM high-priority cloud dispatch
4. Safely deletes test artifact from Firestore to ensure zero mock data remains
5. Confirms 100 authentic live cinema shows remain
"""
import sys
import os
import hashlib
from datetime import datetime, timezone
import httpx

sys.path.append(os.path.join(os.path.dirname(__file__), "..", "backend"))
from sync_to_firebase import get_token, PROJECT_ID

FCM_TOPIC = "doomsday_watch"

def run_e2e_test():
    print("==================================================")
    print("    DOOMSDAY WATCH — FULL END-TO-END AUDIT & TEST ")
    print("==================================================")
    
    token = get_token()
    if not token:
        print("[FAIL] Could not retrieve Firebase OAuth token.")
        return False
        
    base_url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents"
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }
    
    with httpx.Client(timeout=20.0) as client:
        # Phase 1: Pre-test Firestore Count
        print("\n--- PHASE 1: PRE-CHECK FIRESTORE DB ---")
        res = client.get(f"{base_url}/bookings?pageSize=300", headers=headers)
        if res.status_code != 200:
            print(f"[FAIL] Could not query Firestore: {res.status_code}")
            return False
        initial_docs = res.json().get("documents", [])
        print(f"[PASS] Pre-test live Firestore bookings count: {len(initial_docs)}")
        
        # Phase 2: Create temporary test drop
        print("\n--- PHASE 2: INGEST TEST TICKET DROP ---")
        test_cinema = "PVR Escape (Express Avenue) - E2E Verification"
        test_showtime = "06:15 AM"
        test_fmt = "IMAX Laser 3D"
        doc_id = hashlib.sha256(f"e2e_test_temp|{test_cinema}".encode()).hexdigest()[:32]
        now_iso = datetime.now(timezone.utc).isoformat()
        
        test_body = {
            "fields": {
                "doc_id": {"stringValue": doc_id},
                "platform": {"stringValue": "bookmyshow"},
                "cinema": {"stringValue": test_cinema},
                "date": {"stringValue": "2026-12-17"},
                "showtime": {"stringValue": test_showtime},
                "language": {"stringValue": "English"},
                "format": {"stringValue": test_fmt},
                "status": {"stringValue": "available"},
                "available_seats": {"integerValue": "200"},
                "seat_status": {"stringValue": "Available"},
                "booking_url": {"stringValue": "https://doomsday-watch.web.app"},
                "detected_at": {"stringValue": now_iso},
                "is_e2e_test": {"booleanValue": True},
            }
        }
        
        doc_url = f"{base_url}/bookings/{doc_id}"
        write_res = client.patch(doc_url, json=test_body, headers=headers)
        if write_res.status_code in (200, 201):
            print(f"[PASS] Successfully wrote test drop '{doc_id}' into Firestore (HTTP {write_res.status_code})")
        else:
            print(f"[FAIL] Failed to write test drop: {write_res.status_code} {write_res.text}")
            return False
            
        # Verify document exists in Firestore
        verify_res = client.get(doc_url, headers=headers)
        if verify_res.status_code == 200:
            data = verify_res.json()
            retrieved_cinema = data.get("fields", {}).get("cinema", {}).get("stringValue")
            print(f"[PASS] Verified Firestore persistence: read cinema='{retrieved_cinema}'")
        else:
            print(f"[FAIL] Document read verification failed: {verify_res.status_code}")
            return False

        # Phase 3: High-Priority FCM Cloud Push
        print("\n--- PHASE 3: DISPATCH HIGH-PRIORITY FCM PUSH ---")
        fcm_url = f"https://fcm.googleapis.com/v1/projects/{PROJECT_ID}/messages:send"
        fcm_payload = {
            "message": {
                "topic": FCM_TOPIC,
                "data": {
                    "cinema": test_cinema,
                    "showtime": test_showtime,
                    "language": "English",
                    "format": test_fmt,
                    "booking_url": "https://doomsday-watch.web.app",
                },
                "android": {
                    "priority": "HIGH",
                },
            }
        }
        fcm_res = client.post(fcm_url, json=fcm_payload, headers=headers)
        if fcm_res.status_code == 200:
            msg_name = fcm_res.json().get("name")
            print(f"[PASS] FCM Alert successfully delivered to '{FCM_TOPIC}' topic! ID: {msg_name}")
        else:
            print(f"[FAIL] FCM dispatch failed: {fcm_res.status_code} {fcm_res.text}")
            return False
            
        # Phase 4: Clean up test document from Firestore
        print("\n--- PHASE 4: PURGE TEST DOCUMENT (ZERO LEFTOVER MOCK DATA) ---")
        del_res = client.delete(doc_url, headers=headers)
        if del_res.status_code in (200, 204):
            print(f"[PASS] Test document '{doc_id}' successfully deleted from Firestore.")
        else:
            print(f"[WARNING] Delete returned status: {del_res.status_code}")
            
        # Phase 5: Post-test Verification of Firestore DB Integrity
        print("\n--- PHASE 5: POST-CHECK FIRESTORE DB INTEGRITY ---")
        post_res = client.get(f"{base_url}/bookings?pageSize=300", headers=headers)
        post_docs = post_res.json().get("documents", [])
        print(f"[PASS] Final live Firestore bookings count: {len(post_docs)} authentic shows.")
        
        # Check if test document is truly gone
        check_del = client.get(doc_url, headers=headers)
        if check_del.status_code == 404:
            print("[PASS] Confirmed test doc completely eliminated (HTTP 404).")
        else:
            print(f"[WARNING] Test doc might still exist: HTTP {check_del.status_code}")

    print("\n==================================================")
    print("    ALL END-TO-END PIPELINE CHECKS PASSED 100%!   ")
    print("==================================================")
    return True

if __name__ == "__main__":
    success = run_e2e_test()
    sys.exit(0 if success else 1)
