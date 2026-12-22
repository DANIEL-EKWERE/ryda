# Ryda

**Ryda** is the rider (delivery partner) app for **JaraMarket**. Riders use it to sign up, get verified, pick up delivery jobs from a shared pool, and complete deliveries to customers.

It runs alongside the JaraMarket customer and vendor apps and uses the same backend.

---

## Table of Contents

- [Features](#features)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Configuration](#configuration)
- [Firebase & Push Notifications](#firebase--push-notifications)
- [Building for Release](#building-for-release)
- [Testing](#testing)
- [App Icons](#app-icons)
- [License](#license)

---

## Features

- **Rider onboarding**: Sign up, verify by email, then submit personal details and documents (for example, a driver's licence photographed with the camera). The rider sees each review result and the reviewer's reason, and can replace a rejected document from the app.
- **Approval gate**: On every launch the app asks the server where the rider's application stands. Riders who aren't approved go to onboarding, and approved riders go to the dispatch screens.
- **Shared job pool**: Lists claimable deliveries and refreshes every 15 seconds. Several riders see the same pool, so if another rider claims a job first, the app says so and refreshes the list.
- **Incoming orders**: Shows orders still being placed or prepared, so riders can start heading toward an area before the job opens. Riders can't accept from this view; accepting happens only in the pool.
- **Active delivery**: Shows one primary action for the current step (pick up → in transit → delivered or failed). The customer's address and phone number appear only after the rider accepts the job.
- **Location tracking during deliveries only**: The app reports the rider's position every 45 seconds, and skips moves under 50 m. Tracking runs only while the rider has an active job, not whenever they're online, to save battery and mobile data.
- **Delivery history**: Lists past deliveries so riders can check their own totals.
- **Push notifications**: Firebase Cloud Messaging alerts the rider about new jobs. If push isn't set up, the app still works by polling.
- **Light and dark themes**: Follow the phone's system setting.

## Tech Stack

| Area               | Technology                                   |
| ------------------ | -------------------------------------------- |
| Framework          | [Flutter](https://flutter.dev) (Dart SDK `^3.10.0`) |
| Networking         | [`http`](https://pub.dev/packages/http)      |
| Local storage      | [`shared_preferences`](https://pub.dev/packages/shared_preferences) |
| Location           | [`geolocator`](https://pub.dev/packages/geolocator) |
| Push notifications | Firebase Core + Firebase Cloud Messaging     |
| Media capture      | [`image_picker`](https://pub.dev/packages/image_picker) |
| Utilities          | `intl`, `url_launcher`, `flutter_svg`        |

## Project Structure

```
lib/
├── main.dart                 # Entry point: sends signed-in riders to the gate, others to login
├── config/
│   ├── app_config.dart       # API base URL, timeouts, polling and tracking intervals
│   └── theme.dart            # Light and dark themes, brand colours, text styles
├── models/
│   ├── delivery.dart         # A delivery job (pool and accepted versions)
│   ├── incoming_order.dart   # An order riders can see but not accept yet
│   └── onboarding.dart       # Application status, missing details and documents
├── screens/
│   ├── login_screen.dart
│   ├── register_screen.dart
│   ├── verify_email_screen.dart
│   ├── gate_screen.dart      # Picks onboarding or home based on approval status
│   ├── onboarding_screen.dart
│   ├── home_screen.dart      # Rider profile, online status, current job
│   ├── pool_screen.dart      # Shared list of claimable jobs
│   ├── incoming_screen.dart  # Orders not yet open for claiming
│   ├── active_delivery_screen.dart
│   ├── completion_screen.dart
│   └── history_screen.dart
├── services/
│   ├── api_service.dart      # REST client, auth token, rider-friendly errors
│   ├── location_service.dart # Location reporting during active deliveries
│   └── push_service.dart     # FCM setup; failures don't stop the app
└── widgets/
    ├── notify.dart           # Snackbars and alerts
    └── ui.dart               # Shared UI components
```

## Getting Started

### Prerequisites

- Flutter SDK, stable channel, with Dart `^3.10.0`
- Android Studio or VS Code with the Flutter extension
- For iOS: macOS, Xcode, and CocoaPods

Check your setup:

```bash
flutter doctor
```

### Installation

```bash
git clone <repository-url>
cd ryda
flutter pub get
```

### Run

```bash
flutter run
```

## Configuration

The app reads its settings from [`lib/config/app_config.dart`](lib/config/app_config.dart).

| Setting                | Default                                  | Description                          |
| ---------------------- | ---------------------------------------- | ------------------------------------ |
| `baseUrl`              | `https://api.jaramarket.com.ng/jaram`    | Backend API base URL                 |
| `requestTimeout`       | 20 s                                     | Timeout for normal API calls         |
| `uploadTimeout`        | 90 s                                     | Timeout for document uploads         |
| `locationInterval`     | 45 s                                     | How often location is sent during a delivery |
| `poolRefreshInterval`  | 15 s                                     | How often the job pool refreshes     |

To use a different backend, such as staging or local, pass the URL when you build or run:

```bash
flutter run --dart-define=JARA_API_BASE=https://staging.example.com/jaram
```

## Firebase & Push Notifications

The app uses the JaraMarket Firebase project for push notifications.

| Platform | Config file                                | Identifier            |
| -------- | ------------------------------------------ | --------------------- |
| Android  | `android/app/google-services.json`         | `com.jaramarket.ryda` |
| iOS      | `ios/Runner/GoogleService-Info.plist`      | `com.jaramarket.ryda` |

Push is optional. If Firebase isn't configured, `PushService` logs the failure, and the app keeps running and polls for jobs instead.

**iOS:** Push notifications also need:

1. An APNs authentication key (`.p8`) uploaded in Firebase Console → Project Settings → Cloud Messaging.
2. The **Push Notifications** capability added to the Runner target in Xcode.
3. A real device for testing. Push notifications don't arrive on the iOS simulator in most setups.

## Building for Release

### Android

Release builds are signed with the upload key named in `android/key.properties`. Git doesn't track this file.

1. Create an upload keystore (one time only):

   ```bash
   keytool -genkey -v -keystore ~/jara-ryda-upload-keystore.jks \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Create `android/key.properties`:

   ```properties
   storePassword=<password>
   keyPassword=<password>
   keyAlias=upload
   storeFile=/absolute/path/to/jara-ryda-upload-keystore.jks
   ```

3. Build:

   ```bash
   flutter build appbundle --release   # Play Store upload (.aab)
   flutter build apk --release         # APK you can install directly
   ```

   Output: `build/app/outputs/bundle/release/app-release.aab`

> If `key.properties` is missing, release builds use the debug key. That works for local testing, but Play Store won't accept those builds.
>
> Keep the keystore and its passwords backed up somewhere safe and never commit them. If you lose them, you can't upload updates with this key until Google Play support resets it.

### iOS

```bash
cd ios && pod install && cd ..
flutter build ipa --release
```

Set up code signing (Team and provisioning profile) in Xcode under **Runner → Signing & Capabilities**.

### Versioning

Set the version in `pubspec.yaml` as `version: <name>+<build>`, for example `1.0.0+1`. Increase the build number for every store upload.

## Testing

```bash
flutter test      # Run unit and widget tests
flutter analyze   # Run static analysis
```

## App Icons

Icons are generated from `assets/icon/icon.png` and `assets/icon/icon_foreground.png`, which is used for the Android adaptive icon. If you change the artwork, regenerate them:

```bash
dart run flutter_launcher_icons
```

## License

Proprietary software of **JaraMarket**. All rights reserved.
Do not copy, distribute, or modify this code without written permission.
