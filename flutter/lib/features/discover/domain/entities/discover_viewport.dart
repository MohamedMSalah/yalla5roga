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

  DiscoverViewport buffered(double fraction) {
    final longitudePad = width * fraction;
    final latitudePad = height * fraction;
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
