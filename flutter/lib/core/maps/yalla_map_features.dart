/// Alias for [YallaMapFeatures] matching the unified [MapConfig] API.
typedef MapFeatures = YallaMapFeatures;

/// Explicit feature toggles for the unified [AppMap] / [YallaMapView] widget.
///
/// Each screen chooses which map layers, subscriptions, gestures, and controls
/// are active instead of relying on implicit callback presence. Disabling a
/// feature prevents unnecessary initialization and resource usage.
class YallaMapFeatures {
  const YallaMapFeatures({
    this.places = true,
    this.clustering = true,
    this.compactPins = false,
    this.allowPinOverlap = false,
    this.landmarks = true,
    this.regions = false,
    this.personalLocations = true,
    this.accountPersonalLocations = false,
    this.personalLocationsToggle = false,
    this.participantPins = false,
    this.userLocation = true,
    this.locationTracking = false,
    this.routeOverlay = true,
    this.reachabilityOverlay = false,
    this.polygons = false,
    this.recentHighlight = false,
    this.selectionChecks = false,
    this.interactive = true,
    this.gestures = true,
    this.customControls = false,
    this.zoomControls = false,
    this.compass = true,
    this.scaleIndicator = false,
    this.locationButton = true,
    this.offlineStatusBanner = true,
    this.loadingIndicator = false,
  });

  /// Discover map preset. Uses standard clustering and pin sizing so Discover
  /// matches the proven Outing map rendering on native devices.
  const YallaMapFeatures.discover({
    this.accountPersonalLocations = true,
    this.personalLocationsToggle = true,
    this.customControls = true,
    this.locationButton = false,
    this.offlineStatusBanner = false,
    this.zoomControls = false,
    this.compass = false,
    this.scaleIndicator = false,
    this.locationTracking = false,
    this.polygons = false,
    this.loadingIndicator = false,
  }) : places = true,
       clustering = true,
       compactPins = false,
       allowPinOverlap = false,
       landmarks = true,
       regions = true,
       personalLocations = true,
       participantPins = false,
       userLocation = true,
       routeOverlay = true,
       reachabilityOverlay = false,
       recentHighlight = false,
       selectionChecks = false,
       interactive = true,
       gestures = true;

  /// Outing location picker preset (single or multi-select venue picker).
  const YallaMapFeatures.outingPicker({
    this.selectionChecks = false,
    this.customControls = false,
    this.accountPersonalLocations = true,
    this.personalLocationsToggle = true,
    this.locationButton = false,
    this.offlineStatusBanner = true,
    this.zoomControls = false,
    this.compass = true,
    this.scaleIndicator = false,
    this.locationTracking = false,
    this.polygons = false,
    this.loadingIndicator = false,
  }) : places = true,
       clustering = true,
       compactPins = false,
       allowPinOverlap = false,
       landmarks = true,
       regions = false,
       personalLocations = true,
       participantPins = false,
       userLocation = true,
       routeOverlay = true,
       reachabilityOverlay = false,
       recentHighlight = false,
       interactive = true,
       gestures = true;

  /// Smart Meetup map preset (compact preview or interactive group map).
  const YallaMapFeatures.smartMeetup({
    bool compact = false,
    bool groupMap = false,
    this.zoomControls = false,
    this.scaleIndicator = false,
    this.locationTracking = false,
    this.polygons = false,
    this.loadingIndicator = false,
  }) : places = true,
       clustering = !groupMap,
       compactPins = false,
       allowPinOverlap = groupMap,
       landmarks = true,
       regions = false,
       personalLocations = true,
       accountPersonalLocations = false,
       personalLocationsToggle = false,
       participantPins = groupMap,
       userLocation = true,
       routeOverlay = true,
       reachabilityOverlay = true,
       recentHighlight = true,
       selectionChecks = false,
       interactive = true,
       gestures = true,
       customControls = groupMap,
       compass = !groupMap,
       locationButton = !compact && !groupMap,
       offlineStatusBanner = !compact && !groupMap;

  /// Non-interactive single-place preview card preset.
  const YallaMapFeatures.placePreview({
    this.interactive = false,
    this.gestures = false,
    this.zoomControls = false,
    this.compass = false,
    this.scaleIndicator = false,
    this.loadingIndicator = false,
  }) : places = true,
       clustering = false,
       compactPins = false,
       allowPinOverlap = false,
       landmarks = false,
       regions = false,
       personalLocations = false,
       accountPersonalLocations = false,
       personalLocationsToggle = false,
       participantPins = false,
       userLocation = false,
       locationTracking = false,
       routeOverlay = false,
       reachabilityOverlay = false,
       polygons = false,
       recentHighlight = false,
       selectionChecks = false,
       customControls = true,
       locationButton = false,
       offlineStatusBanner = false;

  /// Minimal embedded preview preset for the Home screen.
  const YallaMapFeatures.homePreview({
    this.interactive = false,
    this.places = true,
    this.clustering = false,
    this.userLocation = false,
    this.zoomControls = false,
    this.locationButton = false,
    this.compass = false,
    this.scaleIndicator = false,
    this.loadingIndicator = false,
  }) : compactPins = false,
       allowPinOverlap = false,
       landmarks = false,
       regions = false,
       personalLocations = false,
       accountPersonalLocations = false,
       personalLocationsToggle = false,
       participantPins = false,
       locationTracking = false,
       routeOverlay = false,
       reachabilityOverlay = false,
       polygons = false,
       recentHighlight = false,
       selectionChecks = false,
       gestures = interactive,
       customControls = true,
       offlineStatusBanner = false;

  /// Coordinate picker preset for saved locations and first-location setup.
  const YallaMapFeatures.locationPicker({
    this.interactive = true,
    this.gestures = true,
    this.landmarks = true,
    this.personalLocations = false,
    this.customControls = false,
    this.zoomControls = false,
    this.compass = true,
    this.scaleIndicator = false,
    this.locationButton = false,
    this.locationTracking = false,
    this.polygons = false,
    this.offlineStatusBanner = true,
    this.loadingIndicator = false,
  }) : places = false,
       clustering = false,
       compactPins = false,
       allowPinOverlap = false,
       regions = false,
       accountPersonalLocations = false,
       personalLocationsToggle = false,
       participantPins = false,
       userLocation = true,
       routeOverlay = false,
       reachabilityOverlay = false,
       recentHighlight = false,
       selectionChecks = false;

  final bool places;
  final bool clustering;
  final bool compactPins;
  final bool allowPinOverlap;
  final bool landmarks;
  final bool regions;
  final bool personalLocations;
  final bool accountPersonalLocations;
  final bool personalLocationsToggle;
  final bool participantPins;
  final bool userLocation;
  final bool locationTracking;
  final bool routeOverlay;
  final bool reachabilityOverlay;
  final bool polygons;
  final bool recentHighlight;
  final bool selectionChecks;
  final bool interactive;
  final bool gestures;
  final bool customControls;
  final bool zoomControls;
  final bool compass;
  final bool scaleIndicator;
  final bool locationButton;
  final bool offlineStatusBanner;
  final bool loadingIndicator;

  bool requiresLayerRestart(YallaMapFeatures other) =>
      places != other.places ||
      clustering != other.clustering ||
      compactPins != other.compactPins ||
      allowPinOverlap != other.allowPinOverlap ||
      landmarks != other.landmarks ||
      regions != other.regions ||
      userLocation != other.userLocation ||
      selectionChecks != other.selectionChecks ||
      participantPins != other.participantPins;

  YallaMapFeatures copyWith({
    bool? places,
    bool? clustering,
    bool? compactPins,
    bool? allowPinOverlap,
    bool? landmarks,
    bool? regions,
    bool? personalLocations,
    bool? accountPersonalLocations,
    bool? personalLocationsToggle,
    bool? participantPins,
    bool? userLocation,
    bool? locationTracking,
    bool? routeOverlay,
    bool? reachabilityOverlay,
    bool? polygons,
    bool? recentHighlight,
    bool? selectionChecks,
    bool? interactive,
    bool? gestures,
    bool? customControls,
    bool? zoomControls,
    bool? compass,
    bool? scaleIndicator,
    bool? locationButton,
    bool? offlineStatusBanner,
    bool? loadingIndicator,
  }) => YallaMapFeatures(
    places: places ?? this.places,
    clustering: clustering ?? this.clustering,
    compactPins: compactPins ?? this.compactPins,
    allowPinOverlap: allowPinOverlap ?? this.allowPinOverlap,
    landmarks: landmarks ?? this.landmarks,
    regions: regions ?? this.regions,
    personalLocations: personalLocations ?? this.personalLocations,
    accountPersonalLocations:
        accountPersonalLocations ?? this.accountPersonalLocations,
    personalLocationsToggle:
        personalLocationsToggle ?? this.personalLocationsToggle,
    participantPins: participantPins ?? this.participantPins,
    userLocation: userLocation ?? this.userLocation,
    locationTracking: locationTracking ?? this.locationTracking,
    routeOverlay: routeOverlay ?? this.routeOverlay,
    reachabilityOverlay: reachabilityOverlay ?? this.reachabilityOverlay,
    polygons: polygons ?? this.polygons,
    recentHighlight: recentHighlight ?? this.recentHighlight,
    selectionChecks: selectionChecks ?? this.selectionChecks,
    interactive: interactive ?? this.interactive,
    gestures: gestures ?? this.gestures,
    customControls: customControls ?? this.customControls,
    zoomControls: zoomControls ?? this.zoomControls,
    compass: compass ?? this.compass,
    scaleIndicator: scaleIndicator ?? this.scaleIndicator,
    locationButton: locationButton ?? this.locationButton,
    offlineStatusBanner: offlineStatusBanner ?? this.offlineStatusBanner,
    loadingIndicator: loadingIndicator ?? this.loadingIndicator,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YallaMapFeatures &&
          places == other.places &&
          clustering == other.clustering &&
          compactPins == other.compactPins &&
          allowPinOverlap == other.allowPinOverlap &&
          landmarks == other.landmarks &&
          regions == other.regions &&
          personalLocations == other.personalLocations &&
          accountPersonalLocations == other.accountPersonalLocations &&
          personalLocationsToggle == other.personalLocationsToggle &&
          participantPins == other.participantPins &&
          userLocation == other.userLocation &&
          locationTracking == other.locationTracking &&
          routeOverlay == other.routeOverlay &&
          reachabilityOverlay == other.reachabilityOverlay &&
          polygons == other.polygons &&
          recentHighlight == other.recentHighlight &&
          selectionChecks == other.selectionChecks &&
          interactive == other.interactive &&
          gestures == other.gestures &&
          customControls == other.customControls &&
          zoomControls == other.zoomControls &&
          compass == other.compass &&
          scaleIndicator == other.scaleIndicator &&
          locationButton == other.locationButton &&
          offlineStatusBanner == other.offlineStatusBanner &&
          loadingIndicator == other.loadingIndicator;

  @override
  int get hashCode => Object.hashAll([
    places,
    clustering,
    compactPins,
    allowPinOverlap,
    landmarks,
    regions,
    personalLocations,
    accountPersonalLocations,
    personalLocationsToggle,
    participantPins,
    userLocation,
    locationTracking,
    routeOverlay,
    reachabilityOverlay,
    polygons,
    recentHighlight,
    selectionChecks,
    interactive,
    gestures,
    customControls,
    zoomControls,
    compass,
    scaleIndicator,
    locationButton,
    offlineStatusBanner,
    loadingIndicator,
  ]);
}
