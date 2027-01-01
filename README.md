# Student Companion

A Flutter mobile application for university students to manage recurring class schedules, plan study sessions, and receive reliable background reminders—backed by Firebase and engineered for Android 13+ delivery.

Built as a B.Sc. Computer Science capstone project at First Technical University (Tech-U), Ibadan.

## Key Features

- **Recurring Class Reminders:** Schedules weekly lecture alerts (e.g., 15 minutes before class start times).
- **Study Session Planning:** Lets students create focused study blocks with scheduled local notifications.
- **Notification Deep Linking:** Handles launch and tap payloads (`onDidReceiveNotificationResponse`) to route users into relevant views.
- **Cloud Persistence & Telemetry:** Uses Firebase BoM with Cloud Firestore for data storage and Firebase Analytics for usage tracking.
- **Non-Blocking Startup:** Initializes `Firebase` and `flutter_dotenv` before `runApp()`, then initializes `LocalNotificationService` and Android 13+ `POST_NOTIFICATIONS` requests after the UI mounts so the splash screen never hangs.

## Tech Stack

- **Framework & Language:** Flutter, Dart
- **Backend & Analytics:** Firebase BoM, Cloud Firestore, Firebase Analytics
- **Notifications & Timezones:** `flutter_local_notifications`, `timezone`
- **Configuration:** `flutter_dotenv`
- **Android Build:** Gradle Kotlin DSL (`build.gradle.kts`), Java 17, Compile SDK 36, Core Library Desugaring (`desugar_jdk_libs`)

## Android Notification & Build Notes

- **Exact Alarms:** Configured with `tz.TZDateTime` and `AndroidScheduleMode.exactAllowWhileIdle`, plus manifest declarations for `ScheduledNotificationReceiver`, `ActionBroadcastReceiver`, and `ScheduledNotificationBootReceiver`.
- **Channel Management:** Uses versioned notification channels (e.g., `student_companion_v2`) with high importance/priority to avoid stale OS channel caches.
- **Debugging:** Verified alarm registration and wakeups via `adb shell dumpsys alarm` and `adb logcat`.

## Getting Started

1. Clone the repository:
   ```bash
   git clone [https://github.com/Uduh-oc/student_companion.git](https://github.com/Uduh-oc/student_companion.git)
   cd student_companion
2. install dependencies
   flutter pub get
3. Add your environment file (.env) and Firebase Android config (google-services.json under android/app/).
4. Run the app
   flutter run
   
## Project Status

Completed capstone build. Planned next improvements (if expanding): UI screenshots/demo GIF, automated tests for schedule/timezone math, and signed release APK/AAB distribution.
