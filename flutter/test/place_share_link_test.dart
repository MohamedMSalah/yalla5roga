import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/discover/data/place_share_link.dart';

void main() {
  const id = 'a72d31f1-3910-4b1c-9e8e-1d17a53c7f21';

  test('a shared public branch link opens the same branch', () {
    final link = PlaceShareLink.forPlace(id.toUpperCase());
    expect(link.toString(), 'yalla5roga://place/$id');
    expect(PlaceShareLink.parse(link!), id);
    expect(
      PlaceShareLink.parse(Uri.parse('https://www.yalla5roga.com/place/$id')),
      id,
    );
    expect(
      PlaceShareLink.parse(Uri.parse('https://yalla5roga.com/place/$id')),
      id,
    );
  });

  test('private or unrelated links do not route to a public place', () {
    expect(PlaceShareLink.forPlace('private:$id'), isNull);
    expect(
      PlaceShareLink.parse(Uri.parse('https://example.com/place/$id')),
      isNull,
    );
    expect(
      PlaceShareLink.parse(Uri.parse('https://yalla5roga.com/invite/$id')),
      isNull,
    );
    expect(
      PlaceShareLink.parse(Uri.parse('https://yalla5roga.com/place/$id/extra')),
      isNull,
    );
    expect(
      PlaceShareLink.parse(Uri.parse('yalla5roga://place/invalid')),
      isNull,
    );
  });
}
