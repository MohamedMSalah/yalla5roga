# Yalla 5roga Flutter client

Flutter uses Provider and ChangeNotifier, the Express API, Firebase, and a shared MapLibre map. The [Flutter architecture](../docs/FLUTTER_ARCHITECTURE.md) covers feature boundaries, offline storage, and Smart Meetup compatibility.

From this directory, run `flutter pub get`, then `flutter analyze` and `flutter test`. Run the Android commands from the repository root with the matching environment profile. See [Android setup](../docs/development/FLUTTER_ANDROID_SETUP.md), the [environment reference](../docs/development/ENVIRONMENT_CONFIGURATION.md), and the [testing guide](../docs/development/TESTING.md).

The default OpenFreeMap basemap requires no API key. Android and iOS automatically reuse eligible map resources from recent views through MapLibre's cache. [Map and offline architecture](../docs/FLUTTER_ARCHITECTURE.md#maps-and-offline-storage)

For development and release gates, see the [database and application cutover](../docs/database-v2/application-impact-report.md).

### Smart Meetup

Smart Meetup ranks catalog branches by geographic distance and fairness. Opening a recommended place loads the caller’s transportation options. [Search workflow and OpenAPI verification](../docs/development/SMART_MEETUP_SEARCH.md)
