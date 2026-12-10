/// Identifies the public catalog branch opened by a shared place link.
abstract final class PlaceShareLink {
  static final _publicId = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static bool isPublicId(String id) => _publicId.hasMatch(id);

  static Uri? forPlace(String id) => isPublicId(id)
      ? Uri(scheme: 'yalla5roga', host: 'place', path: '/${id.toLowerCase()}')
      : null;

  static String? parse(Uri uri) {
    final segments = uri.pathSegments;
    final String? id;
    if (uri.scheme == 'https' &&
        const {'yalla5roga.com', 'www.yalla5roga.com'}.contains(uri.host) &&
        segments.length == 2 &&
        segments.first == 'place') {
      id = segments.last;
    } else if (uri.scheme == 'yalla5roga' &&
        uri.host == 'place' &&
        segments.length == 1) {
      id = segments.single;
    } else {
      id = null;
    }
    return id != null && isPublicId(id) ? id.toLowerCase() : null;
  }
}
