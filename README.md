# GeoStamp Camera

A mobile camera app that captures photos and videos with a **live date, time, and location stamp permanently burned** into the saved file. Built with Flutter (frontend) and FastAPI (backend).

## Features

- 📸 **Photo Mode** — tap to capture, stamp burns in automatically, saves to gallery
- 🎥 **Video Mode** — tap to start/stop, FFmpeg burns the stamp into the video file
- 📍 **Live GPS Overlay** — date/time + pincode + city + block + landmark, updating every second
- 🔒 **Offline-First** — capture and save works without internet; uploads queue and retry
- 🔑 **JWT Authentication** — optional backend sync for settings and media backup
- ☁️ **S3-Compatible Storage** — Cloudflare R2 / Supabase Storage for media uploads

## Project Structure

```
Pinshot/
├── backend/                # FastAPI + PostgreSQL backend
│   ├── app/                # Application code
│   │   ├── models/         # SQLAlchemy ORM models
│   │   ├── schemas/        # Pydantic request/response schemas
│   │   ├── routers/        # API endpoint handlers
│   │   ├── services/       # Business logic (auth, storage, geocode)
│   │   └── utils/          # Security helpers (JWT, bcrypt)
│   ├── alembic/            # Database migrations
│   ├── tests/              # pytest async tests
│   ├── Dockerfile
│   └── docker-compose.yml
│
├── geostamp_app/           # Flutter mobile app
│   ├── lib/
│   │   ├── core/           # Constants, theme, routing, utilities
│   │   ├── features/       # Feature modules
│   │   │   ├── camera/     # Camera screen, controls, overlay, provider
│   │   │   ├── auth/       # Login & register screens
│   │   │   ├── settings/   # Settings screen & provider
│   │   │   └── permissions/# Permission request & denied screens
│   │   └── services/       # Location, geocode, media, API, upload queue
│   ├── android/            # Android config (manifest, gradle)
│   ├── ios/                # iOS config (Info.plist, Podfile)
│   └── pubspec.yaml
│
└── README.md
```

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Flutter SDK | ≥ 3.24.0 (stable) | Mobile app |
| Dart | ≥ 3.5.0 | Included with Flutter |
| Python | ≥ 3.11 | Backend API |
| Docker + Compose | Latest | Local backend dev |
| Android Studio / Xcode | Latest | Build & run on devices |
| A physical device | Android 7+ / iOS 15+ | Camera + GPS testing |

---

## 1. Backend Setup

### Environment Variables

```bash
cd backend
cp .env.example .env
# Edit .env with your actual values:
#   DATABASE_URL, JWT_SECRET, GEOCODING_API_KEY,
#   S3_ENDPOINT, S3_ACCESS_KEY, S3_SECRET_KEY, S3_BUCKET, S3_PUBLIC_URL
```

### Run with Docker (recommended)

```bash
cd backend
docker compose up --build
```

This starts PostgreSQL 16 and the FastAPI server on **http://localhost:8000**.

The API auto-runs `alembic upgrade head` on startup to create/migrate tables.

### Run without Docker

```bash
cd backend
python -m venv venv
source venv/bin/activate    # Windows: venv\Scripts\activate
pip install -r requirements.txt

# Start PostgreSQL separately, then:
alembic upgrade head
uvicorn app.main:app --reload --port 8000
```

### Verify

```bash
curl http://localhost:8000/health
# {"status":"ok","timestamp":"..."}
```

### Run Tests

```bash
cd backend
pip install -r requirements.txt  # includes pytest, pytest-asyncio, aiosqlite
pytest tests/ -v
```

Tests use an in-memory SQLite database — no PostgreSQL required.

---

## 2. Flutter App Setup

### Install Dependencies

```bash
cd geostamp_app
flutter pub get
```

### Add Required Assets

Before building, add these files (or use placeholders):

```
assets/sounds/shutter.mp3        # Photo capture sound
assets/sounds/video_start.mp3    # Video start sound
assets/sounds/video_stop.mp3     # Video stop sound
assets/fonts/RobotoMono-Bold.ttf # Stamp overlay font
```

You can download RobotoMono-Bold.ttf from [Google Fonts](https://fonts.google.com/specimen/Roboto+Mono). The app falls back to system fonts if the asset is missing.

### Configure API URL

Edit `lib/core/constants/app_constants.dart`:

```dart
static const String apiBaseUrl = 'http://YOUR_BACKEND_URL:8000';
```

For local development with a physical device, use your machine's LAN IP (not `localhost`).

### Run on Device

```bash
# List connected devices
flutter devices

# Run on a connected Android/iOS device
flutter run

# Run in release mode
flutter run --release
```

> ⚠️ **Use a real device.** Camera, GPS, and FFmpeg do not work properly on emulators.

---

## 3. Environment Variables Reference

### Backend (.env)

| Variable | Description | Example |
|----------|-------------|---------|
| `DATABASE_URL` | PostgreSQL async connection string | `postgresql+asyncpg://postgres:postgres@db:5432/geostamp` |
| `JWT_SECRET` | Secret key for signing JWT tokens | `a-random-64-char-string` |
| `JWT_ALGORITHM` | JWT signing algorithm | `HS256` |
| `JWT_EXPIRE_MINUTES` | Token expiry in minutes | `1440` (24 hours) |
| `GEOCODING_API_KEY` | Google Maps Geocoding API key | `AIza...` |
| `S3_ENDPOINT` | S3-compatible storage endpoint | `https://xxx.r2.cloudflarestorage.com` |
| `S3_ACCESS_KEY` | Storage access key | Your R2/Supabase access key |
| `S3_SECRET_KEY` | Storage secret key | Your R2/Supabase secret key |
| `S3_BUCKET` | Storage bucket name | `geostamp-media` |
| `S3_PUBLIC_URL` | Public URL prefix for stored files | `https://pub-xxx.r2.dev` |
| `CORS_ORIGINS` | Allowed CORS origins (JSON array) | `["http://localhost:3000"]` |

---

## 4. API Endpoints

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| `GET` | `/health` | No | Health check |
| `POST` | `/auth/register` | No | Register new user, returns JWT |
| `POST` | `/auth/login` | No | Login, returns JWT |
| `POST` | `/media/upload` | Yes | Upload stamped photo/video |
| `GET` | `/media` | Yes | List user's media (paginated) |
| `DELETE` | `/media/{id}` | Yes | Delete a media record |
| `GET` | `/settings` | Yes | Get user settings |
| `PUT` | `/settings` | Yes | Update user settings |
| `GET` | `/geocode?lat=&lng=` | No | Reverse geocode proxy |

---

## 5. Release Build

### Android

```bash
cd geostamp_app

# 1. Create a keystore (one-time)
keytool -genkey -v -keystore ~/geostamp-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias geostamp

# 2. Create android/key.properties
echo "storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=geostamp
storeFile=/path/to/geostamp-release.jks" > android/key.properties

# 3. Add signing config to android/app/build.gradle.kts
# (reference key.properties in the signingConfigs block)

# 4. Build release App Bundle
flutter build appbundle --release

# Output: build/app/outputs/bundle/release/app-release.aab
```

### iOS

```bash
cd geostamp_app

# 1. Open in Xcode
open ios/Runner.xcworkspace

# 2. Set your Team & Bundle Identifier in Signing & Capabilities
# 3. Select "Any iOS Device" as build target
# 4. Product → Archive → Distribute App

# Or from CLI:
flutter build ipa --release
```

### Play Store Submission Checklist

- [ ] Privacy policy URL (required — covers camera, location, photo storage)
- [ ] Permission justifications in Play Console:
  - Camera: "Core functionality — capturing photos and videos"
  - Location: "Core functionality — stamping media with GPS coordinates and address"
  - Microphone: "Core functionality — recording audio during video capture"
  - Photos/Storage: "Core functionality — saving stamped media to device gallery"
- [ ] App screenshots and feature graphic
- [ ] Content rating questionnaire
- [ ] Data safety form (location data collected, photos processed on-device)

### App Store Submission Checklist

- [ ] Privacy policy URL
- [ ] App Review notes explaining camera/location usage
- [ ] NSLocationWhenInUseUsageDescription must be clear and specific
- [ ] All Info.plist usage strings must justify the permission
- [ ] Screenshots for required device sizes

---

## 6. Backend Deployment

### Deploy on Render

1. Push `backend/` to a GitHub repo
2. Create a **New Web Service** on [render.com](https://render.com)
3. Set:
   - **Build Command**: `pip install -r requirements.txt`
   - **Start Command**: `alembic upgrade head && uvicorn app.main:app --host 0.0.0.0 --port $PORT`
4. Add a **PostgreSQL** database (Render managed)
5. Set environment variables from `.env.example`
6. Deploy

### Deploy on Railway

1. Push `backend/` to a GitHub repo
2. Create a new project on [railway.app](https://railway.app)
3. Add a **PostgreSQL** plugin
4. Add a **Service** from your GitHub repo, set root directory to `backend/`
5. Railway auto-detects the Dockerfile
6. Set environment variables
7. Deploy

---

## 7. CI/CD (GitHub Actions)

Create `.github/workflows/ci.yml` in your repo root (see the file included in this project).

---

## 8. Testing Checklist (Real Device)

### Setup
- [ ] Install app on a physical Android or iOS device
- [ ] Grant all requested permissions (camera, microphone, location, photos)
- [ ] Ensure GPS is enabled and device has a location fix

### Photo Capture
- [ ] Tap capture in Photo mode → photo saves to gallery
- [ ] Open saved photo → verify date/time/location stamp is burned into the image
- [ ] Verify stamp shows correct current time (DD/MM/YYYY HH:MM:SS format)
- [ ] Verify stamp shows location (pincode, city, landmark)
- [ ] Test with shutter sound ON and OFF

### Video Capture
- [ ] Tap to start recording → red indicator appears
- [ ] Tap to stop → processing dialog with progress appears
- [ ] After processing, video saves to gallery
- [ ] Open saved video → verify stamp is permanently burned in every frame
- [ ] Test with video sound ON and OFF
- [ ] Record a 30-second video — expect 10-20s processing time

### Camera Controls
- [ ] Switch front/back camera works
- [ ] Flash toggle cycles through modes (off → auto → on → torch)
- [ ] No zoom controls visible or functional (pinch does nothing)
- [ ] No pause/resume controls visible

### Location & Geocoding
- [ ] Walk 50+ metres → overlay updates with new address
- [ ] Turn off WiFi/data → stamp falls back to GPS coordinates
- [ ] Location overlay updates every second (time ticks)

### Offline Behavior
- [ ] Turn on airplane mode → capture still works, saves to gallery
- [ ] Turn network back on → queued uploads process automatically

### Permissions
- [ ] Deny camera permission → permission screen appears with explanation
- [ ] Permanently deny a permission → "Open Settings" button shown
- [ ] Re-grant in settings, return to app → camera screen loads

### Settings
- [ ] Toggle shutter sound → captures respect the setting
- [ ] Toggle video sound → recording start/stop respects the setting
- [ ] Settings persist after app restart

### Auth (if backend is running)
- [ ] Register with email/password → success
- [ ] Login → success
- [ ] Logout → settings show login option again
- [ ] Register with duplicate email → error shown

---

## Known Limitations & Mitigations

| Limitation | Impact | Mitigation |
|-----------|--------|------------|
| **Video FFmpeg burn-in is slow** | 15-30s for 1-min 1080p on mid-range phones | Progress dialog shown; uses `ultrafast` preset; runs off main thread |
| **Indian address geocoding** | Block names and landmarks often missing | Falls back to subLocality/thoroughfare; shows raw coordinates when unavailable |
| **Reverse geocoding accuracy** | Platform geocoder varies by region | Backend proxy with Google Maps API provides better coverage |
| **Front camera flash** | Most front cameras don't support flash modes | Flash mode errors caught silently; flash button disabled when unsupported |
| **FFmpeg on emulator** | x86 emulators may crash with FFmpeg | Always test on a physical device |
| **Large video files** | Processing time scales with duration | `ultrafast` FFmpeg preset trades compression for speed |

---

## License

Private — All rights reserved.
