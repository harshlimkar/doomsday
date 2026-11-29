# Doomsday Watch

> Autonomous Real-Time Ticket Monitoring and Critical Lock-Screen Alert System for *Avengers: Doomsday* (Chennai - 17 December 2026)

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Android](https://img.shields.io/badge/Android-14%20--%2016-3DDC84?logo=android&logoColor=white)](https://android.com)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore%20%7C%20FCM-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com)
[![Python](https://img.shields.io/badge/Backend-Python%203.11+-3776AB?logo=python&logoColor=white)](https://python.org)
[![GCP Free Tier](https://img.shields.io/badge/GCP-Always%20Free%20Tier-4285F4?logo=googlecloud&logoColor=white)](https://cloud.google.com/free)

---

## Overview

**Doomsday Watch** is an automated ticket monitoring and critical emergency alerting system engineered to detect ticket availability for ***Avengers: Doomsday*** across cinemas in **Chennai** for the opening date of **17 December 2026**.

The system polls authorized booking feeds from **District.in** (both English and Tamil releases) and **BookMyShow** (via TicketRadar indexing) every 30 seconds, persists verified showtimes into **Cloud Firestore**, and broadcasts immediate alarms to the companion Android application that ring continuously even when the device is locked.

---

## Key Features

### 1. High-Performance Cinema Listing UI
- **Black and Green Theme:** Clean dark-mode aesthetic with `#090A0C` background and `#00E676` green indicators.
- **System Font and Icons:** Zero emojis used throughout the user interface, notifications, or logs. Standard Material design icons and typography ensure native performance.
- **Theater Grouping:** Shows are categorized by cinema venue with theater logo avatars, location subtitles, non-cancellable tags, and official platform badges (**District** and **BookMyShow**).
- **Showtime Pills:** Interactive rounded buttons displaying format (IMAX, 2D, 3D, RGB Laser, Dolby Atmos), language, screen/audi, and real-time available seat count (highlighted in green).

### 2. First Day First Show (FDFS) Priority
- Dedicated banner highlighting earliest confirmed available showtimes (e.g., 06:00 AM, 06:10 AM, 06:30 AM) on **17 December 2026**.
- Displays cinema name, time, format, language, and booking platform. Shows are strictly pulled from verified live sources without fabricated entries.

### 3. Dual-Language Interface (English and Tamil)
- Real-time bilingual toggle (`EN` | `தமிழ்`) translating the entire application interface.
- Filters allow sorting by language (`All`, `Tamil`, `English`) and booking provider (`All`, `District`, `BookMyShow`).

### 4. User Registration and Profiles
- Streamlined registration flow: Full Name, 10-digit Mobile Number, and Continue button.
- User profile is saved to Firestore under `/users/{phoneNumber}` and cached locally via `SharedPreferences`.

### 5. Secure Admin Access and User Management
- **Authorized Admin Number:** Configurable via `.env` (`ADMIN_PHONE`) and verified server-side.
- **Dynamic Password Prompt:** Entering the authorized admin phone number dynamically reveals the "Admin Security Password" input field.
- **Server-Side Verification:** The admin password is never hardcoded in client source code or committed to repositories. Authentication uses a server-managed SHA-256 salted hash stored in Firestore `/admin_auth/credentials`.
- **Admin Dashboard:** Authorized administrators can view registered users (names, phone numbers, registration timestamps), manage user accounts, and view live monitoring statistics. Normal users are strictly blocked from accessing admin functions.

### 6. Repeating Lock-Screen Alarm Engine
- **Lock-Screen Playback:** Uses native Android `MediaPlayer`, `WakeLock`, and `KeyguardManager` with full-screen intent to wake the screen and loop an urgent siren over the lock screen.
- **30-Second Repeat:** Continues ringing every 30 seconds until acknowledged.
- **Instant Dismissal:** A prominent floating "STOP ALARM" button immediately releases the wake lock and silences audio.

### 7. Duplicate Prevention and 30-Second Polling
- Polling daemon queries live endpoints on a 30-second interval.
- Employs deterministic SHA-256 ID hashing based on theater name, date, time, and format.
- In-memory cache suppresses redundant alerts, ensuring notifications and sirens fire strictly for newly detected ticket openings.

---

## Architecture

```
+-------------------------------------------------------------------+
|                           DATA SOURCES                            |
|  - District.in (English: Mm5dpqTqJz | Tamil: chjP5dFQh1)          |
|  - TicketRadar (BookMyShow Live Feeds)                            |
+---------------------------------+---------------------------------+
                                  |
                                  v
+---------------------------------+---------------------------------+
|                      PYTHON BACKEND MONITOR                       |
|  - Asynchronous polling every 30 seconds                          |
|  - Deterministic SHA-256 ID deduplication                         |
|  - Application Default Credentials (Zero-Secret GCP IAM)          |
+-----------------+-------------------------------+-----------------+
                  |                               |
                  v                               v
+-----------------+---------------+ +-------------+-----------------+
|         CLOUD FIRESTORE         | |      FIREBASE CLOUD MSG       |
|    - /bookings/{id}             | |   Topic: doomsday_watch       |
|    - /users/{phone}             | |   High-priority data payloads |
|    - /admin_auth/credentials    | +-------------+-----------------+
+-----------------+---------------+               |
                  |                               |
                  +---------------+---------------+
                                  |
                                  v
+---------------------------------+---------------------------------+
|                       ANDROID APPLICATION                         |
|  - Flutter UI: Black & Green, Theater Cards, FDFS, Tamil Toggle   |
|  - Native Kotlin: WakeLock + MediaPlayer AlarmBroadcastReceiver   |
|  - Dynamic Admin Authentication & User Management Panel           |
+-------------------------------------------------------------------+
```

---

## Directory Structure

```
doomsday/
|-- app/                                # Flutter Android Application
|   |-- android/                        # Native Android configuration
|   |   `-- app/src/main/
|   |       |-- AndroidManifest.xml     # Full-screen intent & wake-lock permissions
|   |       |-- kotlin/.../
|   |       |   |-- AlarmBroadcastReceiver.kt # MediaPlayer, WakeLock, and audio loop
|   |       |   |-- AlarmPlugin.kt      # MethodChannel bridge
|   |       |   |-- BootReceiver.kt     # Alarm restoration on device reboot
|   |       |   `-- MainActivity.kt     # Lock-screen display & keyguard flags
|   |       `-- res/                    # Adaptive Avengers icons (anydpi-v26, mipmap)
|   |-- assets/
|   |   |-- bms_logo.png                # Official BookMyShow platform logo
|   |   |-- district_logo.png           # Official District platform logo
|   |   `-- doomsday_poster.png         # High-resolution Doctor Doom artwork
|   |-- lib/
|   |   |-- auth_service.dart           # User profile & salted SHA-256 admin verification
|   |   |-- firebase_options.dart       # Firebase configuration
|   |   |-- localization.dart           # English & Tamil dictionary mappings
|   |   `-- main.dart                   # Cinema UI, FDFS header, search/filter & admin panel
|   `-- pubspec.yaml
|
|-- backend/                            # Python Monitoring Service
|   |-- monitor.py                      # 30-second monitoring daemon with deduplication
|   |-- sync_to_firebase.py             # Direct Firestore synchronization script
|   |-- test_monitor.py                 # Unit tests (hash IDs, duplicate checks)
|   |-- Dockerfile                      # Production container spec
|   `-- requirements.txt                # Python dependencies
|
|-- deploy/                             # Cloud Deployment Automation
|   `-- setup_vm.sh                     # Automated provisioning script for GCP e2-micro
|
|-- firebase.json                       # Firebase project configuration
`-- firestore.rules                     # Cloud Firestore security rules
```

---

## Getting Started

### Prerequisites
- **Flutter SDK:** 3.x+
- **Android SDK:** API 26 through 36
- **Python:** 3.10+
- **Firebase CLI:** `npm install -g firebase-tools`
- **Connected Android Device:** USB debugging enabled

### Application Build and Installation

```bash
cd app

# Fetch Flutter packages
flutter pub get

# Run static analysis
flutter analyze

# Build Release APK
flutter build apk --release

# Install onto connected Android device
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

### Backend Monitor Execution

```bash
cd backend

# Create virtual environment
python -m venv venv
# On Windows:
.\venv\Scripts\activate
# On Linux/macOS:
source venv/bin/activate

# Install dependencies
pip install -r requirements.txt

# Run unit tests
pytest test_monitor.py -v

# Run monitor
python monitor.py
```

---

## Security Model

1. **Zero Hardcoded Secrets:** No plain text passwords, API keys, or private keys exist in the Flutter codebase or git history.
2. **Salted Hash Admin Verification:** Admin credentials use a SHA-256 hash combined with a server-managed salt stored in `/admin_auth/credentials`.
3. **Firestore Security Rules:**
   - `/bookings/*`: Public read access for client live updates; writes restricted to backend service accounts.
   - `/users/{phone}`: Users can only read and write their own profile document.
   - `/admin_auth/*`: Public read for credentials lookup; modification restricted.

---

## License

This project is for personal use and informational cinema ticket monitoring under the MIT License.
