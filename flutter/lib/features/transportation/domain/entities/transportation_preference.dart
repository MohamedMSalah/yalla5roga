enum TransportationMode {
  car('CAR'),
  motorcycle('MOTORCYCLE'),
  metro('METRO'),
  walking('WALKING'),
  bicycle('BICYCLE'),
  motorScooter('MOTOR_SCOOTER'),
  taxi('TAXI');

  const TransportationMode(this.code);
  final String code;
}

class TransportationPreference {
  const TransportationPreference({required this.defaultMode});

  final TransportationMode? defaultMode;
}
