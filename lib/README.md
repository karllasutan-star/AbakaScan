# AbakaScan

AbakaScan is an abaca fiber classification system with a web application and an Android application. It uses image processing and machine learning to classify supported fiber grades: **JK, S-I, and S-S2**.

The Android application supports offline classification and local history. Saved phone analyses automatically upload to the backend when it becomes reachable and the user has a valid online session. Administrators can review uploaded phone analyses alongside web classifications.

## Main Features

### Regular Users
- Register, verify an email address, and sign in.
- Recover and reset passwords.
- Select fiber images for classification.
- View the assigned grade, model confidence, and grade scores.
- Review saved classification records.
- Classify images offline using the Android application.
- Automatically upload saved phone analyses when connected to the backend.
- Change the backend address inside the APK without rebuilding it.

### Administrators
- View account and classification totals.
- Review registered users and administrator accounts.
- Create administrator accounts.
- Monitor classification records across users.
- View grade distribution and model-score summaries.

## Technologies

| Component | Technology |
|---|---|
| Web and mobile interface | Flutter and Dart |
| Backend API | FastAPI and Python |
| Classification models | Two-stage CNN pipeline |
| Android inference | ONNX Runtime |
| Central database | PostgreSQL |
| Phone database | SQLite |
| Native Android integration | Kotlin |
| Session storage | Flutter Secure Storage |

## Classification Workflow

1. The user selects an image.
2. The system screens the material before grading.
3. Accepted images are classified into a supported grade.
4. The application displays the classification result.
5. Successful analyses are saved for later review.

Web classifications are processed and saved through the backend. Android classifications run locally and remain available offline.

## Automatic Synchronization

The Android application uploads saved analyses after classification, when the app resumes, and periodically while it is active.

Each uploaded analysis retains its original image, grade, scores, model information, and recorded time. Persistent record identifiers prevent duplicate uploads during retries.

If the backend is unavailable, analyses remain saved on the phone. An expired online session requires signing in again before uploading can continue.

Synchronization uploads phone records to the server. Existing web records are not downloaded into phone history. Deleting a phone copy does not delete an already-uploaded server copy.

## Project Structure

```text
AbakaScan/
├── lib/          Flutter screens, providers, services, and widgets
├── android/      Native Android integration and offline storage
├── backend/      FastAPI routes, services, models, and database configuration
└── assets/       Images, offline models, and model fixtures
```

## Requirements

- Flutter with a Dart version compatible with `pubspec.yaml`
- Python and the backend dependencies
- PostgreSQL
- Android development tools for building the APK
- The required trained model files and offline assets

## Run the Backend

Configure `backend/.env` with the PostgreSQL connection, JWT, and email settings.

From the project root:

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

## Run the Web Application

From the project root in another terminal:

```powershell
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

## Build the Android Application

```powershell
flutter build apk --release
```

The APK is generated at:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Before signing in on the phone, configure Server Address using the laptop's reachable backend URL, such as:

```text
http://192.168.1.225:8000
```

For local network access, the phone and laptop must share an accessible network, and the backend must be running. Initial account setup requires an online login and phone screen-lock authentication.

## Deployment Scope

The current setup uses a locally hosted backend. Offline classification remains available on the configured Android workspace, while authentication, synchronization, and administrator monitoring require backend access.