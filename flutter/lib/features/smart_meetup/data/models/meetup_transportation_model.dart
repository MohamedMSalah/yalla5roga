import '../../domain/entities/meetup_transportation.dart';

abstract final class MeetupTransportationModel {
  static List<MeetupTransportationOption> fromJson(
    Map<String, dynamic> json,
    MeetupTransportationRequest request,
  ) {
    if (json['placeId'] != request.placeId ||
        json['inputVersion'] != request.inputVersion) {
      throw const FormatException('Invalid meetup transportation response');
    }
    final options = <MeetupTransportationOption>[];
    final seen = <MeetupTransportMode>{};
    for (final row
        in (json['options'] as List).whereType<Map<String, dynamic>>()) {
      final mode = MeetupTransportMode.values
          .where((value) => value.code == row['mode'])
          .firstOrNull;
      final status = MeetupTransportAvailability.values
          .where((value) => value.code == row['availability'])
          .firstOrNull;
      if (mode == null || status == null) continue;
      final available = status == MeetupTransportAvailability.available;
      if (row.containsKey('isAvailable') && row['isAvailable'] != available) {
        continue;
      }
      final duration = available ? _nonnegative(row['durationSeconds']) : null;
      final distance = available ? _nonnegative(row['distanceMeters']) : null;
      if (available && (duration == null || distance == null)) continue;
      if (!seen.add(mode)) continue;
      options.add(
        MeetupTransportationOption(
          mode: mode,
          availability: status,
          durationSeconds: duration,
          distanceMeters: distance,
          isBest: available && row['isBest'] == true,
        ),
      );
    }
    options.sort((a, b) {
      final duration = (a.durationSeconds ?? double.infinity).compareTo(
        b.durationSeconds ?? double.infinity,
      );
      if (duration != 0) return duration;
      if (a.isBest != b.isBest) return a.isBest ? -1 : 1;
      return a.mode.index.compareTo(b.mode.index);
    });
    return List.unmodifiable(options);
  }

  static double? _nonnegative(Object? value) =>
      value is num && value.isFinite && value >= 0 ? value.toDouble() : null;
}
