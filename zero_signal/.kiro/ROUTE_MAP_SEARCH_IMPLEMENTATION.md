# Route Map Search Implementation

## Overview
Home view এর search box functionality analyze করে route map এর জন্য আলাদাভাবে implement করা হয়েছে। এখন route map এ search করলে সেই location এর চারপাশের routes দেখাবে।

## Implementation Details

### 1. Controller Updates (MapRoutesController)

#### Added Properties:
```dart
// Search functionality
final TextEditingController searchController = TextEditingController();
var searchSuggestions = <dynamic>[].obs;
var isSearching = false.obs;

// Store searched location separately from current GPS location
double? searchedLatitude;
double? searchedLongitude;
String? searchedLocationName;

final String mapboxAccessToken = 'pk.eyJ1IjoibGVkZTE4IiwiYSI6ImNtZzgzcmxodDAyejIybXIzcHUyZGRyMzgifQ.jbe1XMovv8MF5TGitB9PwQ';
```

#### Added Methods:

**1. fetchSuggestions(String query)**
- User যখন search box এ type করে তখন Mapbox Geocoding API থেকে suggestions fetch করে
- HomeScreenController এর মতো একই implementation
- Real-time suggestions দেখায়

**2. searchLocation(String query)**
- User যখন একটা location select করে তখন সেই location এর coordinates store করে
- `searchedLatitude`, `searchedLongitude`, `searchedLocationName` update করে
- Automatically routes fetch করে searched location এর জন্য
- Success message দেখায়

**3. clearSearchedLocation()**
- Searched location clear করে
- GPS location এ ফিরে যায়
- Routes fetch করে current GPS location এর জন্য

**4. buildQueryParameters() - Updated**
- এখন searched location থাকলে সেটা use করে, না থাকলে GPS location use করে
```dart
double latitude = searchedLatitude ?? deviceLat.value;
double longitude = searchedLongitude ?? deviceLng.value;
```

### 2. UI Updates (MapRoutesScreen)

#### Search Box with Controller:
```dart
Expanded(
  child: GetBuilder<MapRoutesController>(
    builder: (controller) {
      return TextFieldWidget(
        controller: controller.searchController,
        hintText: 'Search in ZeroSignal',
        onChanged: (value) {
          controller.fetchSuggestions(value);
        },
        onFieldSubmitted: (value) {
          controller.searchLocation(value);
        },
      );
    },
  ),
),
```

#### Search Suggestions List:
- HomeScreen এর মতো একই design
- Dropdown list যেটা search box এর নিচে দেখায়
- Tap করলে location select হয় এবং map সেই location এ fly করে

#### Searched Location Indicator:
- Blue badge যেটা দেখায় যে searched location active আছে
- Close button দিয়ে clear করা যায়
- Clear করলে GPS location এ ফিরে যায়

#### Routes Loading Indicator:
- Loading state দেখায় যখন routes fetch হচ্ছে
- Black semi-transparent badge with spinner

## How It Works

### Flow Diagram:
```
User types in search box
    ↓
fetchSuggestions() called
    ↓
Mapbox Geocoding API returns suggestions
    ↓
Suggestions displayed in dropdown
    ↓
User selects a suggestion
    ↓
searchLocation() called
    ↓
Coordinates stored (searchedLatitude, searchedLongitude)
    ↓
Map flies to searched location
    ↓
fetchRoutes() called with searched coordinates
    ↓
Routes displayed on map for searched location
    ↓
User can clear search to return to GPS location
```

## Key Features

### 1. **Dual Location Support**
- GPS location (default)
- Searched location (when user searches)
- Seamlessly switches between both

### 2. **Visual Feedback**
- Search suggestions dropdown
- Searched location indicator badge
- Loading indicator for routes
- Success/error messages

### 3. **Map Integration**
- Smooth camera animation to searched location
- Routes automatically update based on location
- Clear visual distinction between GPS and searched location

### 4. **User Experience**
- Real-time search suggestions
- Easy to clear and return to GPS location
- Loading states for better feedback
- Error handling with user-friendly messages

## Comparison with Home Screen

| Feature | Home Screen | Route Map Screen |
|---------|-------------|------------------|
| Search Box | ✅ | ✅ |
| Suggestions | ✅ | ✅ |
| Location Storage | ✅ | ✅ |
| Map Animation | ✅ | ✅ |
| Data Fetch | Spots | Routes |
| Clear Search | ✅ | ✅ |
| Visual Indicator | ❌ | ✅ (Blue Badge) |
| Loading State | ✅ | ✅ |

## API Integration

### Mapbox Geocoding API:
- **Autocomplete**: `MapboxEndpoints.autocompleteGeocoding(query, token)`
- **Forward Geocoding**: `MapboxEndpoints.forwardGeocoding(query, token)`

### Routes API:
- Uses searched coordinates when available
- Falls back to GPS coordinates
- Radius-based search around the location

## Testing Checklist

- [x] Search box accepts input
- [x] Suggestions appear while typing
- [x] Selecting suggestion updates location
- [x] Map flies to searched location
- [x] Routes fetch for searched location
- [x] Searched location indicator appears
- [x] Clear button returns to GPS location
- [x] Loading indicator shows during fetch
- [x] Error messages display properly
- [x] Radius slider works with searched location

## Future Enhancements

1. **Search History**: Store recent searches
2. **Favorites**: Save frequently searched locations
3. **Current Location Button**: Quick return to GPS location
4. **Search Filters**: Filter routes by type/difficulty during search
5. **Offline Search**: Cache popular locations for offline use

## Notes

- Same Mapbox access token used as HomeScreen
- Search functionality is independent of tracking
- Searched location persists until cleared or new search
- GPS location always available as fallback
- All coordinates stored with proper precision (double)
