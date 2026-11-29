# 🚨 Doomsday Watch

> **Autonomous Real-Time Ticket Monitoring & Critical Alert System for *Avengers: Doomsday* (Chennai • 17 December 2026)**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Android](https://img.shields.io/badge/Android-14%20--%2016-3DDC84?logo=android&logoColor=white)](https://android.com)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore%20%7C%20FCM-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com)
[![Python](https://img.shields.io/badge/Backend-Python%203.11+-3776AB?logo=python&logoColor=white)](https://python.org)
[![GCP Free Tier](https://img.shields.io/badge/GCP-Always%20Free%20Tier-4285F4?logo=googlecloud&logoColor=white)](https://cloud.google.com/free)

---

## 📌 Overview

**Doomsday Watch** is an end-to-end event-driven monitoring and critical alerting system designed to track ticket releases for ***Avengers: Doomsday*** in **Chennai on 17 December 2026**. 

The system continuously polls live booking endpoints across **District.in** (both English and Tamil language formats) and **BookMyShow** (via TicketRadar indexing), synchronizes showtimes to **Cloud Firestore** in real time, and broadcasts loud lock-screen alarms to the companion Android app the second tickets open.

```
┌─────────────────────────────────────────────────────────────┐
│                       DATA SOURCES                          │
│  • District.in (English: Mm5dpqTqJz | Tamil: chjP5dFQh1)    │
│  • TicketRadar (BookMyShow Live Feeds)                      │
└──────────────────────────────┬──────────────────────────────┘
                               │
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                 PYTHON BACKEND MONITOR                      │
│  • Asynchronous scraping via HTTPX & BeautifulSoup          │
│  • SHA-256 deterministic showtime deduplication             │
│  • Zero-secret GCP IAM Application Default Credentials      │
└──────────────┬──────────────────────────────┬───────────────┘
               │                              │
               ▼                              ▼
┌─────────────────────────────┐  ┌────────────────────────────┐
│      CLOUD FIRESTORE        │  │     FIREBASE CLOUD MSG     │
│   (avengers-doomsday-mcu)   │  │   Topic: doomsday_watch    │
│  • /bookings (live shows)   │  │  • High-priority wake-up   │
│  • /monitor_status/current  │  │    data payloads           │
└──────────────┬──────────────┘  └────────────┬───────────────┘
               │                              │
               └──────────────┬───────────────┘
                              │ Real-Time Stream & FCM
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                 NATIVE FLUTTER ANDROID APP                  │
│  • Doctor Doom cinematic dark theme with live show cards    │
│  • Custom Avengers metallic adaptive launcher icon          │
│  • Screen wake-up on locked device (PowerManager WakeLock)  │
│  • Continuous looping siren via native MediaPlayer          │
│  • Full-Screen Intent notification with one-tap STOP ALARM  │
└─────────────────────────────────────────────────────────────┘
```

---

## ✨ Features

- **Multi-Format District.in Tracking:** Scrapes Next.js server state (`arrangedSessions`) for:
  - **English 3D / IMAX** (`frmtid=Mm5dpqTqJz`)
  - **Tamil 3D / 2D** (`frmtid=chjP5dFQh1`)
- **BookMyShow Indexing:** Monitors live BookMyShow Chennai feeds via server-rendered TicketRadar endpoints without Cloudflare blocks or headless browser overhead.
- **Lock Screen Wake-Up Alarm:**
  - Uses `PowerManager.ACQUIRE_CAUSES_WAKEUP` and `SCREEN_BRIGHT_WAKE_LOCK` to wake up locked devices.
  - Native `MediaPlayer` on `AudioAttributes.USAGE_ALARM` with `isLooping = true`.
  - Android `setShowWhenLocked(true)`, `setTurnScreenOn(true)`, and `USE_FULL_SCREEN_INTENT`.
  - Infinite vibration waveform until user taps **STOP ALARM**.
- **Real-Time Stream UI:** Single-screen Flutter interface with Firestore stream listeners, live seat counts, booking deep-links, and monitor status badges.
- **Zero-Cost Deployment (₹0 / month):** Designed specifically to run on Google Cloud Platform's `e2-micro` Always Free tier VM in `us-central1` using attached IAM service accounts (no stored secret keys).

---

## 📁 Repository Structure

```
doomsday/
├── app/                                # Flutter Android Application
│   ├── android/                        # Native Android configuration
│   │   └── app/src/main/
│   │       ├── AndroidManifest.xml     # Full-screen intent & wake-lock permissions
│   │       ├── kotlin/.../
│   │       │   ├── AlarmBroadcastReceiver.kt # MediaPlayer, WakeLock, and siren control
│   │       │   ├── AlarmPlugin.kt      # Flutter <-> Native MethodChannel bridge
│   │       │   ├── BootReceiver.kt     # Alarm restoration on device reboot
│   │       │   └── MainActivity.kt     # Lock screen display & keyguard dismissal
│   │       └── res/                    # Adaptive Avengers icons (anydpi-v26, mipmap)
│   ├── assets/
│   │   └── doomsday_poster.png         # High-resolution Doctor Doom movie poster
│   ├── lib/
│   │   ├── firebase_options.dart       # Firebase client configuration
│   │   └── main.dart                   # Single-screen UI, StreamBuilder & FCM handler
│   └── pubspec.yaml
│
├── backend/                            # Python Monitoring Service
│   ├── monitor.py                      # Main monitoring daemon with FCM dispatch
│   ├── sync_to_firebase.py             # Direct Firestore REST synchronization script
│   ├── test_monitor.py                 # Unit tests (hash IDs, Next.js parsing)
│   ├── Dockerfile                      # Production container spec
│   └── requirements.txt                # Python dependencies
│
├── deploy/                             # Cloud Deployment Automation
│   └── setup_vm.sh                     # Automated provisioning script for GCP e2-micro
│
├── firebase.json                       # Firebase project configuration
└── firestore.rules                     # Cloud Firestore security rules
```

---

## 🚀 Getting Started

### 1. Prerequisites
- **Flutter SDK** 3.x+
- **Android SDK** (API 26 to 36)
- **Python** 3.10+
- **Firebase CLI** (`npm install -g firebase-tools`)
- **Google Cloud SDK** (`gcloud`)

### 2. App Setup & Installation
```bash
cd app

# Fetch Flutter dependencies
flutter pub get

# Build Release APK
flutter build apk --release

# Install directly to connected Android phone via ADB
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

### 3. Backend Monitor Setup
```bash
cd backend

# Create and activate virtual environment
python -m venv venv
# Windows:
.\venv\Scripts\activate
# Linux/macOS:
source venv/bin/activate

# Install requirements
pip install -r requirements.txt

# Run unit tests
pytest test_monitor.py -v

# Run local monitor
python monitor.py
```

---

## ☁️ Google Cloud Always-Free Deployment

The monitor runs continuously on a Google Cloud `e2-micro` instance at **₹0 / month**:

1. **Create Always Free VM in `us-central1`:**
   ```bash
   gcloud compute instances create doomsday-monitor \
     --project=avengers-doomsday-mcu \
     --zone=us-central1-a \
     --machine-type=e2-micro \
     --image-family=ubuntu-2204-lts \
     --image-project=ubuntu-os-cloud \
     --boot-disk-size=30GB \
     --boot-disk-type=pd-standard \
     --scopes=cloud-platform
   ```

2. **Deploy Service via SSH:**
   ```bash
   gcloud compute scp --recurse backend doomsday-monitor:~/ --zone=us-central1-a
   gcloud compute ssh doomsday-monitor --zone=us-central1-a
   ```

3. **Enable Systemd Service:**
   ```bash
   sudo systemctl enable --now doomsday-monitor
   ```

---

## 🔒 Security & Rules

- **Zero Client Secrets:** The Flutter app contains no service account private keys or credentials.
- **IAM Application Default Credentials:** The backend authenticates directly through GCP VM metadata token servers.
- **Firestore Security Rules:** Read access is public so verified app clients can stream live ticket availability, while write operations are strictly restricted to backend service accounts.

---

## 📄 License
This project is for personal use and informational monitoring purposes under the MIT License.
