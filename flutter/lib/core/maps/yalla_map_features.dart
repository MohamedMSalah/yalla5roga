/// Explicit feature toggles for the unified [AppMap] / [YallaMapView] widget.
///
/// Each screen chooses which map layers and controls are active instead of
/// relying on implicit callback presence.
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
    this.routeOverlay = true,
    this.reachabilityOverlay = false,
    this.recentHighlight = false,
    this.selectionChecks = false,
    this.interactive = true,
    this.customControls = false,
    this.locationButton = true,
    this.offlineStatusBanner = true,
  });

  /// Discover map preset. Uses standard clustering and pin sizing so Discover
  /// matches the proven Outing map rendering on native devices.
  const YallaMapFeatures.discover({
    this.accountPersonalLocations = true,
    this.personalLocationsToggle = true,
    this.customControls = true,
    this.locationButton = false,
    this.offlineStatusBanner = false,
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
       interactive = true;

  /// Outing location picker preset (single or multi-select venue picker).
  const YallaMapFeatures.outingPicker({
    this.selectionChecks = false,
    this.customControls = false,
    this.accountPersonalLocations = true,
    this.personalLocationsToggle = true,
    this.locationButton = false,
    this.offlineStatusBanner = true,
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
       interactive = true;

  /// Smart Meetup map preset (compact preview or interactive group map).
  const YallaMapFeatures.smartMeetup({
    bool compact = false,
    bool groupMap = false,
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
       customControls = groupMap,
       locationButton = !compact && !groupMap,
       offlineStatusBanner = !compact && !groupMap;

  /// Non-interactive single-place preview card preset.
  const YallaMapFeatures.placePreview()
    : places = true,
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
      routeOverlay = false,
      reachabilityOverlay = false,
      recentHighlight = false,
      selectionChecks = false,
      interactive = false,
      customControls = true,
      locationButton = false,
      offlineStatusBanner = false;

  /// Coordinate picker preset for saved locations and first-location setup.
  const YallaMapFeatures.locationPicker({
    this.interactive = true,
    this.landmarks = true,
    this.personalLocations = false,
    this.customControls = false,
    this.locationButton = false,
    this.offlineStatusBanner = true,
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
  final bool routeOverlay;
  final bool reachabilityOverlay;
  final bool recentHighlight;
  final bool selectionChecks;
  final bool interactive;
  final bool customControls;
  final bool locationButton;
  final bool offlineStatusBanner;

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
    bool? routeOverlay,
    bool? reachabilityOverlay,
    bool? recentHighlight,
    bool? selectionChecks,
    bool? interactive,
    bool? customControls,
    bool? locationButton,
    bool? offlineStatusBanner,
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
    routeOverlay: routeOverlay ?? this.routeOverlay,
    reachabilityOverlay: reachabilityOverlay ?? this.reachabilityOverlay,
    recentHighlight: recentHighlight ?? this.recentHighlight,
    selectionChecks: selectionChecks ?? this.selectionChecks,
    interactive: interactive ?? this.interactive,
    customControls: customControls ?? this.customControls,
    locationButton: locationButton ?? this.locationButton,
    offlineStatusBanner: offlineStatusBanner ?? this.offlineStatusBanner,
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
          routeOverlay == other.routeOverlay &&
          reachabilityOverlay == other.reachabilityOverlay &&
          recentHighlight == other.recentHighlight &&
          selectionChecks == other.selectionChecks &&
          interactive == other.interactive &&
          customControls == other.customControls &&
          locationButton == other.locationButton &&
          offlineStatusBanner == other.offlineStatusBanner;

  @override
  int get hashCode => Object.hash(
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
    routeOverlay,
    reachabilityOverlay,
    recentHighlight,
    selectionChecks,
    interactive,
    customControls,
    locationButton,
    offlineStatusBanner,
  );
}
