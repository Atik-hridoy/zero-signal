---
inclusion: always
---

# Project Structure & Conventions

## Folder Organization

```
zero_signal/lib/
├── main.dart                    # App entry point, Mapbox initialization
├── my_app.dart                  # Root widget, GetX configuration, routing
├── constant/                    # App-wide constants
│   ├── api_end_point.dart      # API endpoint URLs
│   ├── app_colors.dart         # Color palette (AppColor class)
│   ├── app_icon_path.dart      # Icon asset paths
│   ├── app_image_path.dart     # Image asset paths
│   └── app_strings.dart        # Localized strings (AppStrings class)
├── routes/                      # Navigation configuration
│   ├── app_routes.dart         # Route name constants
│   ├── app_routes_file.dart    # GetX route definitions
│   └── all_bindings.dart       # Dependency injection bindings
├── screen/                      # UI screens (feature-based organization)
│   ├── auth/                   # Authentication screens
│   ├── home_screen/            # Main map screen
│   ├── my_spots_screen/        # Spot management
│   ├── my_routes_screen/       # Route management
│   ├── social_screen/          # Social features
│   ├── profile/                # User profile
│   └── [feature]_screen/       # Other feature screens
├── repository/                  # Data layer (API calls, data management)
│   ├── auth_repo/              # Authentication repositories
│   ├── route_repository/       # Route data operations
│   └── [feature]_repository.dart
├── service/                     # Business logic services
│   ├── api_service/            # HTTP client configuration
│   ├── local_database/         # Local storage (SharedPreferences)
│   ├── storage/                # Storage keys and service
│   └── sockets/                # WebSocket operations
├── navigation/                  # Navigation-specific logic
│   ├── navigation_controller.dart
│   ├── instruction_engine.dart
│   └── navigation_tts.dart
├── widget/                      # Reusable UI components
│   ├── appbar_widget/
│   ├── button_widget/
│   ├── text_field_widget/
│   └── text_widget/
└── utils/                       # Utility functions
    ├── app_log/                # Logging utilities
    ├── extension.dart          # Dart extensions
    └── languages.dart          # GetX translations
```

## Naming Conventions

### Files & Folders
- **Snake case**: All file and folder names use lowercase with underscores (e.g., `my_spots_screen.dart`)
- **Screen folders**: Named as `[feature]_screen/` containing screen, controller, model, and widget subfolders
- **Suffixes**: 
  - Screens: `_screen.dart`
  - Controllers: `_controller.dart`
  - Repositories: `_repository.dart`
  - Models: `_model.dart`
  - Widgets: `_widget.dart`

### Classes
- **Pascal case**: Class names use PascalCase (e.g., `HomeScreenController`)
- **Controllers**: Suffix with `Controller` and extend `GetxController`
- **Repositories**: Suffix with `Repository`
- **Models**: Suffix with `Model`
- **Constants**: Static classes (e.g., `AppColor`, `AppStrings`)

### Variables
- **Camel case**: Variable names use camelCase (e.g., `selectedIndex`)
- **Observable variables**: Use `.obs` suffix for GetX reactive variables
- **Private variables**: Prefix with underscore (e.g., `_repository`)

## Architecture Patterns

### Screen Structure
Each feature screen typically contains:
```
[feature]_screen/
├── [feature]_screen.dart        # UI implementation
├── controller/
│   └── [feature]_controller.dart # Business logic (GetX)
├── model/
│   └── [feature]_model.dart     # Data models
└── widget/
    └── [custom_widget].dart     # Screen-specific widgets
```

### Controller Pattern
```dart
class FeatureController extends GetxController {
  final Repository _repository = Repository();
  var observableData = <Type>[].obs;
  var isLoading = false.obs;
  
  @override
  void onInit() {
    super.onInit();
    // Initialization logic
  }
  
  Future<void> fetchData() async {
    // Business logic
  }
}
```

### Repository Pattern
```dart
class FeatureRepository {
  final ApiServices _apiServices = ApiServices();
  
  Future<ResponseModel> getData() async {
    try {
      final response = await _apiServices.get(endpoint);
      return ResponseModel.fromJson(response.data);
    } catch (e) {
      rethrow;
    }
  }
}
```

### Widget Usage
- **Reusable widgets**: Located in `lib/widget/` for app-wide use
- **Screen-specific widgets**: Located in screen's `widget/` subfolder
- **Responsive sizing**: Use `ScreenUtil` for all dimensions (e.g., `20.w`, `30.h`)

## Constants & Configuration

### Colors
- Defined in `lib/constant/app_colors.dart` as static constants in `AppColor` class
- Usage: `AppColor.backgroundColor`, `AppColor.yello`

### Strings
- Defined in `lib/constant/app_strings.dart` as static getters with `.tr` for localization
- Usage: `AppStrings.signIn`, `AppStrings.email`

### Assets
- Icons: `assets/icons/` (referenced in `app_icon_path.dart`)
- Images: `assets/images/` (referenced in `app_image_path.dart`)
- Fonts: `assets/fonts/` (Outfit family: Regular, Medium, SemiBold, Bold)

## State Management

- **GetX**: Primary state management solution
- **Reactive variables**: Use `.obs` for observable state
- **Controllers**: Injected via GetX dependency injection
- **Navigation**: Use `Get.to()`, `Get.toNamed()`, `Get.back()`
- **Dialogs**: Use `Get.dialog()`, custom dialogs in `lib/widget/showCustomDialog.dart`
- **Snackbars**: Use custom `AppSnackBar` from `lib/widget/app_snack_bar/`

## Code Style

- **Linting**: Follow `flutter_lints` rules (configured in `analysis_options.yaml`)
- **Imports**: Group by SDK, packages, then relative imports
- **Formatting**: Use `flutter format` for consistent code style
- **Error handling**: Use try-catch blocks in repositories and controllers
- **Logging**: Use custom `AppLog` and `ErrorLog` from `lib/utils/app_log/`

## API Integration

- **Base service**: `ApiServices` class in `lib/service/api_service/`
- **Endpoints**: Defined in `lib/constant/api_end_point.dart`
- **HTTP client**: Dio package for all network requests
- **Error handling**: Centralized in repository layer
- **Authentication**: Token stored in SharedPreferences via `StorageService`

## Local Storage

- **SharedPreferences**: For simple key-value pairs (via `PrefsHelper`)
- **Hive**: For complex offline data storage
- **Storage keys**: Defined in `lib/service/storage/storage_key.dart`
- **Service wrapper**: `StorageService` for abstraction
