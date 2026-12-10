import 'dart:math' as math;

/// Geographic bounds follow the Places API order. Longitude can wrap around
/// the anti-meridian, including during zoom changes at world scale.
class DiscoverViewport {
  const DiscoverViewport._(this.west, this.south, this.east, this.north);

  static DiscoverViewport? parse(String input) {
    final parsed = input.split(',').map(double.tryParse).toList();
    if (parsed.length != 4 || parsed.any((n) => n == null || !n.isFinite)) {
      return null;
    }
    final [west, south, east, north] = parsed.cast<double>();
    if (west.abs() > 180 ||
        east.abs() > 180 ||
        south < -90 ||
        north > 90 ||
        north <= south ||
        east == west ||
        west == 180 && east == -180) {
      return null;
    }
    return DiscoverViewport._(west, south, east, north);
  }

  final double west, south, east, north;
  double get width => east >= west ? east - west : east + 360 - west;
  double get height => north - south;
  double get centerLatitude => (north + south) * .5;
  double get centerLongitude => _wrap(west + width * .5);
  String get key => [
    west,
    south,
    east,
    north,
  ].map((value) => value.toStringAsFixed(6)).join(',');

  bool contains(DiscoverViewport other) {
    if (south > other.south || north < other.north) return false;
    if (width >= 360) return true;
    final offset = (other.west - west + 360) % 360;
    return offset + other.width <= width;
  }

  bool containsPoint(double? latitude, double? longitude) =>
      latitude != null &&
      longitude != null &&
      latitude >= south &&
      latitude <= north &&
      (width >= 360 || (longitude - west + 360) % 360 <= width);

  bool sameBrowsingArea(DiscoverViewport other, double buffer) =>
      buffered(buffer).contains(other) &&
      other.width >= width * (1 - buffer) &&
      other.height >= height * (1 - buffer) &&
      other.width <= width * (1 + buffer) &&
      other.height <= height * (1 + buffer);

  DiscoverViewport buffered(double fraction) {
    return _padded(width * fraction, height * fraction);
  }

  DiscoverViewport centered(double fraction) {
    final inset = (1 - fraction) * .5;
    return DiscoverViewport._(
      _wrap(west + width * inset),
      south + height * inset,
      _wrap(west + width * (1 - inset)),
      north - height * inset,
    );
  }

  DiscoverViewport expanded(double fraction, {required double maxKm}) {
    final latitudeDegrees = maxKm / 111.32;
    final longitudeDegrees =
        latitudeDegrees /
        math.max(.1, math.cos(centerLatitude * math.pi / 180));
    return _padded(
      math.min(width * fraction, longitudeDegrees),
      math.min(height * fraction, latitudeDegrees),
    );
  }

  DiscoverViewport _padded(double longitudePad, double latitudePad) {
    final fullWidth = width + 2 * longitudePad >= 360;
    return DiscoverViewport._(
      fullWidth ? -180 : _wrap(west - longitudePad),
      math.max(-90, south - latitudePad),
      fullWidth ? 180 : _wrap(west + width + longitudePad),
      math.min(90, north + latitudePad),
    );
  }

  static double _wrap(double value) => (value + 180) % 360 - 180;
}
