class ManualParticipantDraft {
  const ManualParticipantDraft({
    required this.latitude,
    required this.longitude,
    this.displayName,
    this.approximateArea,
  });

  final double latitude, longitude;
  final String? displayName, approximateArea;
}

class StandaloneParticipant {
  const StandaloneParticipant({
    required this.id,
    required this.isOwner,
    this.displayName,
    this.approximateArea,
    this.latitude,
    this.longitude,
  });

  final String id;
  final bool isOwner;
  final String? displayName, approximateArea;
  final double? latitude, longitude;
}
