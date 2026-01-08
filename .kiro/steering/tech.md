---
inclusion: always
---

# Technology Stack

## Framework & Language

- **Flutter**: Cross-platform mobile framework (SDK >=3.4.1)
- **Dart**: Primary programming language
- **Platform Support**: Android (SDK 21+), iOS (11.0+), Web (limited)

## Architecture & State Management

- **GetX**: Primary framework for state management, dependency injection, and navigation
- **Repository Pattern**: Data layer abstraction for API and local storage
- **Controller Pattern**: Business logic separated from UI using GetX controllers
- **Clean Architecture**: Clear separation between UI, business logic, and data layers

## Key Dependencies

### Mapping & Location
- `mapbox_maps_flutter` (2.17.0): Interactive maps and navigation
- `geolocator` (14.0.2): GPS and location services

### Networking & Storage
- `dio` (5.9.0): HTTP client for API communication
- `shared_preferences` (2.5.4): Local key-value storage
- `hive` & `hive_flutter` (2.2.3): Local database for offline data
- `path_provider` (2.1.5): File system access

### UI & Responsiveness
- `flutter_screenutil` (5.9.3): Responsive design utilities (design size: 430x932)
- `google_fonts` (6.3.2): Custom typography
- `google_nav_bar` (5.0.7): Bottom navigation

### Authentication & Forms
- `flutter_otp_text_field` (1.5.1): OTP input fields
- `pin_code_fields` (8.0.1): PIN code entry

### Media & Communication
- `image_picker` (1.2.1): Camera and gallery access
- `socket_io_client` (3.1.3): Real-time chat via WebSockets
- `record` (6.1.2): Audio recording
- `audioplayers` (6.5.1): Audio playback
- `flutter_tts` (4.2.3): Text-to-speech for navigation

### Utilities
- `intl` (0.20.2): Internationalization and date formatting
- `permission_handler` (11.3.1): Runtime permissions
- `fluttertoast` (9.0.0): Toast notifications
- `table_calendar` (3.2.0): Calendar widget
- `screenshot` (3.0.0): Screenshot capture

## Common Commands

### Setup & Installation
```bash
# Install dependencies
flutter pub get

# Using FVM (Flutter Version Management)
fvm use stable
fvm flutter pub get

# Code generation (if needed)
flutter packages pub run build_runner build
```

### Running the App
```bash
# Run on connected device
flutter run

# Run on specific device
flutter run -d <device-id>

# Run in release mode
flutter run --release
```

### Testing
```bash
# Run unit tests
flutter test

# Run integration tests
flutter test integration_test/
```

### Building
```bash
# Build APK (Android)
flutter build apk

# Build App Bundle (Android)
flutter build appbundle

# Build iOS
flutter build ios

# Build for web
flutter build web
```

### Code Quality
```bash
# Analyze code
flutter analyze

# Format code
flutter format .
```

## Environment Configuration

- **Mapbox Token**: Set in `lib/main.dart` via `MapboxOptions.setAccessToken()`
- **Environment Variables**: Stored in `.env` file (not in repository)
- **API Endpoints**: Defined in `lib/constant/api_end_point.dart`

## Build Configuration

- **Android**: Gradle-based build system (Kotlin DSL)
- **iOS**: Xcode project configuration
- **Linting**: Uses `flutter_lints` package (configured in `analysis_options.yaml`)
- **Screen Orientation**: Portrait only (locked in `main.dart`)
