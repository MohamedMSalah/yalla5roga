import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/features/discover/data/datasources/local_catalog_search.dart';
import 'package:yalla_5roga/features/discover/domain/entities/catalog_search_text.dart';

void main() {
  final pyramids = CatalogSearchDocument.fromRecord({
    'name_en': 'Pyramids Mall',
    'name_ar': 'بيراميدز مول',
    'aliases': ['Pyramids Shopping Center'],
    'search_geography': ['Giza', 'الجيزة'],
  });

  test('index batch normalization preserves documents and postings', () {
    final indexText = CatalogSearchIndexText();
    for (final area in ['Maadi', 'Mohandessin', 'Maadi']) {
      final record = <String, dynamic>{
        'name_en': 'Café Pyramids Mall $area',
        'name_ar': 'بيراميدز مول ٧',
        'aliases': ['Piramids Shopping Centre', 'Pyramids Mall'],
        'search_geography': ['Giza', 'الجيزة', area],
        'search_category': ['Cafés', 'مقاهي'],
        'search_vibes': ['Quiet', 'هادئ'],
        'address': 'Dokki, Giza',
      };
      final original = CatalogSearchDocument.fromRecord(record);
      final cached = CatalogSearchDocument.fromRecord(
        record,
        indexText: indexText,
      );
      expect(cached.encode(), original.encode());
      expect(cached.indexTokens, orderedEquals(original.indexTokens));
      expect(cached.trigrams, unorderedEquals(original.trigrams));
    }
  });

  test('primary exact, prefix and infix precede alternatives and typos', () {
    final query = CatalogSearchQuery('garden');
    final scores =
        [
              {'name': 'Garden'},
              {'name': 'Garden Centre'},
              {'name': 'Rosegardens'},
              {
                'name': 'The Park',
                'aliases': ['Garden'],
              },
              {'name': 'Graden'},
            ]
            .map(
              (record) => query.score(CatalogSearchDocument.fromRecord(record)),
            )
            .toList();
    expect(scores.last, greaterThan(0));
    for (var i = 1; i < scores.length; i++) {
      expect(scores[i - 1], greaterThan(scores[i]));
    }
  });

  test(
    'partial, misspelled, swapped and mixed-script names find the venue',
    () {
      for (final query in [
        'pyr',
        'Piramids Mall',
        'Pyrmaids Mall',
        'Pyramidds Mall',
        'بيراميدز مول',
        'pyr مول',
        'pyramids shopping',
      ]) {
        expect(
          CatalogSearchQuery(query).score(pyramids),
          greaterThan(0),
          reason: query,
        );
      }
      expect(CatalogSearchQuery('unrelated museum').score(pyramids), 0);
    },
  );

  test(
    'English-only and Arabic-only records support transliterated lookup',
    () {
      final arabic = CatalogSearchDocument.fromRecord({
        'name_ar': 'حديقة الأزهر',
      });
      final english = CatalogSearchDocument.fromRecord({
        'name_en': 'Pyramids Mall',
      });
      expect(
        CatalogSearchQuery('7adee2et el azhar').score(arabic),
        greaterThan(0),
      );
      expect(CatalogSearchQuery('بيراميدز مول').score(english), greaterThan(0));
      expect(CatalogSearchQuery('12').tokens, contains('12'));
      expect(catalogTextMatches('Eskendereya', ['الإسكندرية']), isTrue);
      expect(catalogTextMatches('Maady', ['المعادي']), isTrue);
      expect(catalogTextMatches('Mohandseen', ['المهندسين']), isTrue);
      expect(catalogTextMatches('Doki', ['الدقي']), isTrue);
    },
  );

  test(
    'explicit intent resolves catalog facet IDs and retains unmatched terms',
    () {
      const facets = [
        CatalogSearchFacet(
          id: 'maadi-id',
          kind: 'area',
          terms: ['المعادي', 'Maadi'],
        ),
        CatalogSearchFacet(
          id: 'restaurant',
          kind: 'category',
          terms: ['Restaurants', 'مطاعم'],
        ),
        CatalogSearchFacet(id: 'quiet', kind: 'vibe', terms: ['Quiet', 'هادئ']),
      ];
      final intent = CatalogSearchQuery(
        'مطاعم رخيصة في المعادي',
        facets: facets,
      );
      expect(intent.constraints, {
        'category': {'restaurant'},
        'area': {'maadi-id'},
      });
      expect(intent.budget, 'low');
      expect(intent.hasText, isFalse);
      final mixed = CatalogSearchQuery(
        'مطاعم 4.5+ في المعادي Nile',
        facets: facets,
      );
      expect(mixed.minRating, 4.5);
      expect(mixed.tokens, contains('nile'));
      expect(
        CatalogSearchQuery('مكان هادي للمذاكرة', facets: facets).constraints,
        {
          'vibe': {'quiet'},
        },
      );
      expect(
        CatalogSearchQuery('Maadi Gardens', facets: facets).constraints,
        isEmpty,
      );
    },
  );

  test('exact names rank above metadata and encoding preserves matches', () {
    final query = CatalogSearchQuery('Pyramids Mall');
    final other = CatalogSearchDocument.fromRecord({
      'name': 'A different shop',
      'address': 'Pyramids Mall',
    });
    expect(query.score(pyramids), greaterThan(query.score(other)));
    final decoded = CatalogSearchDocument.decode(pyramids.encode());
    expect(query.score(decoded), query.score(pyramids));
    expect(pyramids.trigrams.intersection(query.trigrams), isNotEmpty);
    expect(CatalogSearchQuery('pir"*').ftsExpression, isNot(contains('"*"')));
  });
}
