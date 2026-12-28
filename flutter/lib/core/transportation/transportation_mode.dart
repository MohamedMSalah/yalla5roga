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

  static TransportationMode? fromCode(Object? code) =>
      values.where((mode) => mode.code == code).firstOrNull;
}
