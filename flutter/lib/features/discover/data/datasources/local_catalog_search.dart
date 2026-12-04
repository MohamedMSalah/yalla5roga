import 'dart:convert';
import 'dart:math' as math;

import 'package:yalla_5roga/features/discover/domain/entities/catalog_search_text.dart';

/// Reuses normalization while building one bounded SQLite batch.
class CatalogSearchIndexText {
  final _phrases = <String, Set<String>>{};
  final _terms = <String, Set<String>>{};

  Set<String> phraseVariants(String label) =>
      _variants(_phrases, label, catalogPhraseVariants);

  Set<String> termVariants(String token) =>
      _variants(_terms, token, catalogTermVariants);

  static Set<String> _variants(
    Map<String, Set<String>> cache,
    String input,
    Set<String> Function(String) expand,
  ) {
    final cached = cache[input];
    if (cached != null) return cached;
    final variants = expand(input);
    if (cache.length < 2048) cache[input] = variants;
    return variants;
  }
}

class CatalogSearchDocument {
  CatalogSearchDocument._(
    this._names,
    this._aliases,
    this._attributes, [
    this._fuzzyAttributes,
    this._prepared,
    this._indexText,
  ]);

  factory CatalogSearchDocument.fromRecord(
    Map<String, dynamic> row, {
    CatalogSearchIndexText? indexText,
  }) {
    final phraseVariants = indexText?.phraseVariants ?? catalogPhraseVariants;
    List<String> values(Iterable<String> keys) => {
      for (final key in keys)
        if (row[key] case final String label)
          ...phraseVariants(label)
        else if (row[key] case final Iterable labels)
          for (final label in labels.whereType<String>().take(20))
            ...phraseVariants(label),
    }.map((phrase) => _bounded(phrase, 180)).toList(growable: false);
    final facets = values([
      'search_geography',
      'search_category',
      'search_vibes',
    ]);
    return CatalogSearchDocument._(
      values(['name', 'name_ar', 'name_en']),
      values(['aliases', 'brand_name', 'brand_aliases', 'branch_name']),
      [
        ...facets,
        ...values(['address']),
      ],
      facets,
      null,
      indexText,
    );
  }

  factory CatalogSearchDocument.decode(String value) {
    final parts = jsonDecode(value) as List<dynamic>;
    return CatalogSearchDocument._(
      (parts[0] as List<dynamic>).cast<String>(),
      (parts[1] as List<dynamic>).cast<String>(),
      (parts[2] as List<dynamic>).cast<String>(),
      null,
      parts.length == 4
          ? (parts[3] as List<dynamic>).cast<List<dynamic>>()
          : null,
    );
  }

  final List<String> _names, _aliases, _attributes;
  final List<String>? _fuzzyAttributes;
  final List<List<dynamic>>? _prepared;
  final CatalogSearchIndexText? _indexText;

  late final List<String> _nameTokens =
      _prepared?[0].cast<String>() ?? _phraseTokens(_names, _indexText);
  late final List<String> _aliasTokens =
      _prepared?[1].cast<String>() ?? _phraseTokens(_aliases, _indexText);
  late final List<String> _attributeTokens =
      _prepared?[2].cast<String>() ?? _phraseTokens(_attributes, _indexText);
  late final List<String> tokens = {
    ..._nameTokens,
    ..._aliasTokens,
    ..._attributeTokens,
  }.toList(growable: false);

  Iterable<String> get indexTokens => [
    ...tokens,
    for (final phrase in {..._names, ..._aliases}) '=$phrase',
  ];
  late final Set<String> trigrams = _trigramsFor({
    ..._nameTokens,
    ..._aliasTokens,
    if (_fuzzyAttributes case final facets?)
      ..._phraseTokens(facets, _indexText),
  });

  String encode() => jsonEncode([
    _names,
    _aliases,
    const [],
    [_nameTokens, _aliasTokens, _attributeTokens],
  ]);
}

class CatalogSearchFacet {
  const CatalogSearchFacet({
    required this.id,
    required this.kind,
    required this.terms,
  });

  final String id, kind;
  final List<String> terms;
}

/// Prepared once for a catalog revision. A query probes only its own phrases.
class CatalogSearchFacetIndex {
  CatalogSearchFacetIndex(Iterable<CatalogSearchFacet> facets) {
    for (final facet in facets) {
      final identity = facet.id.replaceAll(RegExp('[-_]'), ' ');
      final qualifiers = _facetSynonyms[facet.kind];
      final terms = {
        ...facet.terms,
        if (!RegExp('^[0-9a-f-]{36}\$').hasMatch(facet.id)) identity,
      };
      if (qualifiers != null) {
        for (final entry in qualifiers.entries) {
          if (entry.value.any(
            (term) => terms.any(
              (label) =>
                  normalizeCatalogText(label) == normalizeCatalogText(term),
            ),
          )) {
            terms.addAll(entry.value);
          }
        }
      }
      for (final term in terms.expand(catalogPhraseVariants).toSet()) {
        if (term.isEmpty || term.split(' ').length > 5) continue;
        (_phrases[term] ??= []).add(facet);
      }
    }
  }

  final _phrases = <String, List<CatalogSearchFacet>>{};
}

class CatalogSearchQuery {
  static const exactNameScore = 1000;
  static const prefixNameScore = 900;
  static const infixNameScore = 800;

  factory CatalogSearchQuery(
    String raw, {
    Iterable<CatalogSearchFacet> facets = const [],
    CatalogSearchFacetIndex? facetIndex,
  }) {
    final text = _bounded(raw, 160);
    final ratingMatch = _rating.firstMatch(text);
    final minRating = ratingMatch == null
        ? null
        : double.tryParse(
            normalizeCatalogText(ratingMatch[1]!).replaceAll(' ', '.'),
          );
    final normalized = normalizeCatalogText(
      ratingMatch == null
          ? text
          : text.replaceRange(ratingMatch.start, ratingMatch.end, ' '),
    );
    final words = normalized
        .split(' ')
        .where((word) => word.isNotEmpty)
        .take(12)
        .toList(growable: false);
    final phrases = (facetIndex ?? CatalogSearchFacetIndex(facets))._phrases;
    final used = <int>{};
    final constraints = <String, Set<String>>{};
    String? budget;
    for (var start = 0; start < words.length; start++) {
      final previous = start > 0 ? words[start - 1] : null;
      for (var count = math.min(5, words.length - start); count > 0; count--) {
        final end = start + count;
        final phrase = words.sublist(start, end).join(' ');
        final isEntireQuery = start == 0 && end == words.length;
        final matches = phrases[phrase]
            ?.where((facet) {
              return switch (facet.kind) {
                'area' ||
                'governorate' ||
                'country' => isEntireQuery || _inside.contains(previous),
                'brand' => _brandWords.contains(previous),
                'category' || 'category_group' =>
                  start == 0 || _categoryWords.contains(previous),
                'vibe' => true,
                _ => false,
              };
            })
            .toList(growable: false);
        final matchedBudget = _budgetWords[phrase];
        if (matchedBudget == null && (matches?.isEmpty ?? true)) continue;
        budget ??= matchedBudget;
        if (matches != null && matches.isNotEmpty) {
          // A location name may also appear as its enclosing governorate. An
          // exact higher-level name is the safer interpretation of that term.
          final kind = _facetPriority.firstWhere(
            (kind) => matches.any((facet) => facet.kind == kind),
          );
          final ids = constraints.putIfAbsent(kind, () => <String>{});
          ids.addAll(
            matches
                .where((facet) => facet.kind == kind)
                .map((facet) => facet.id),
          );
        }
        if (_inside.contains(previous) ||
            _brandWords.contains(previous) ||
            _categoryWords.contains(previous)) {
          used.add(start - 1);
        }
        used.addAll(Iterable.generate(count, (index) => start + index));
        start = end - 1;
        break;
      }
    }
    final queryWords = [
      for (var index = 0; index < words.length; index++)
        if (!used.contains(index) &&
            (used.isEmpty || !_intentStopWords.contains(words[index])))
          _bounded(words[index], 40),
    ].take(8).toList(growable: false);
    return CatalogSearchQuery._(queryWords, budget, minRating, constraints);
  }

  CatalogSearchQuery._(
    this._words,
    this.budget,
    this.minRating,
    this.constraints,
  );

  final List<String> _words;
  final String? budget;
  final double? minRating;
  final Map<String, Set<String>> constraints;
  bool get hasText => _words.isNotEmpty;
  late final List<Set<String>> _variants = _words
      .map(catalogTermVariants)
      .toList();
  late final List<List<_SearchTerm>> _prepared = _variants
      .map((variants) => variants.map(_SearchTerm.new).toList(growable: false))
      .toList(growable: false);
  late final _fuzzyByWord = List.generate(
    _words.length,
    (_) => <String, double>{},
  );
  late final String phrase = _words.join(' ');
  late final List<String> tokens = _variants
      .expand((terms) => terms)
      .toSet()
      .take(45)
      .toList(growable: false);
  late final Set<String> trigrams = _trigramsFor(tokens);
  late final String? ftsExpression = !hasText
      ? null
      : _words.map((term) => '"$term"*').join(' OR ');

  int primaryPhraseScore(CatalogSearchDocument document) {
    if (!hasText) return 0;
    if (document._names.contains(phrase)) return exactNameScore;
    if (document._names.any((name) => name.startsWith(phrase))) {
      return prefixNameScore;
    }
    if (phrase.length >= 3 &&
        document._names.any((name) => name.contains(phrase))) {
      return infixNameScore;
    }
    return 0;
  }

  double score(CatalogSearchDocument document) {
    if (!hasText) return 1;
    final primary = primaryPhraseScore(document);
    if (primary > 0) return primary.toDouble();
    if (document._aliases.contains(phrase)) return 700;
    if (document._aliases.any((name) => name.startsWith(phrase))) return 680;
    if (phrase.length >= 3 &&
        document._aliases.any((name) => name.contains(phrase))) {
      return 660;
    }

    var total = 0.0;
    for (var index = 0; index < _words.length; index++) {
      final token = _words[index];
      final variants = _prepared[index];
      final fuzzy = _fuzzyByWord[index];
      var best = _bestToken(token, variants, document._nameTokens, fuzzy);
      if (best < .85) {
        best = math.max(
          best,
          _bestToken(token, variants, document._aliasTokens, fuzzy) * .85,
        );
      }
      if (best < .6) {
        best = math.max(
          best,
          _bestToken(token, variants, document._attributeTokens, fuzzy) * .6,
        );
      }
      if (best == 0) return 0;
      total += best;
    }
    return 120 + 500 * total / _words.length;
  }
}

const _facetPriority = [
  'country',
  'governorate',
  'area',
  'category',
  'category_group',
  'vibe',
  'brand',
];
const _inside = {'in', 'within', 'في', 'بمنطقه', 'بمحافظه'};
const _brandWords = {'brand', 'براند', 'ماركه'};
const _categoryWords = {'category', 'نوع', 'فئه'};
const _intentStopWords = {
  'a',
  'the',
  'and',
  'places',
  'place',
  'مكان',
  'اماكن',
  'و',
};
final _rating = RegExp(
  r'(?<![0-9٠-٩۰-۹])([1-5١-٥۱-۵](?:[.٫][0-9٠-٩۰-۹])?)\s*(?:\+|stars?\b|نجوم|نجمه|نجمة)',
  caseSensitive: false,
);
const _budgetWords = {
  'cheap': 'low',
  'affordable': 'low',
  'budget friendly': 'low',
  'low budget': 'low',
  'رخيص': 'low',
  'رخيصه': 'low',
  'اقتصادي': 'low',
  'اقتصاديه': 'low',
  'medium budget': 'medium',
  'متوسط السعر': 'medium',
  'expensive': 'high',
  'high budget': 'high',
  'luxury': 'high',
  'غالي': 'high',
  'غاليه': 'high',
  'فاخر': 'high',
};
const _facetSynonyms = {
  'category': {
    'food': ['restaurant', 'restaurants', 'مطعم', 'مطاعم'],
    'cafe': [
      'cafe',
      'cafes',
      'coffee shop',
      'كافيه',
      'كافيهات',
      'مقهي',
      'مقاهي',
    ],
  },
  'vibe': {
    'quiet': ['quiet', 'peaceful', 'هادي', 'هادئ', 'هدوء'],
    'study': [
      'study',
      'study friendly',
      'مذاكره',
      'للمذاكره',
      'مناسب للمذاكره',
    ],
  },
};

String _bounded(String value, int length) =>
    value.length <= length ? value : value.substring(0, length);

List<String> _phraseTokens(
  Iterable<String> phrases,
  CatalogSearchIndexText? indexText,
) => phrases
    .expand((phrase) => phrase.split(' '))
    .where((word) => word.isNotEmpty)
    .map((word) => _bounded(word, 40))
    .expand(indexText?.termVariants ?? catalogTermVariants)
    .toSet()
    .take(180)
    .toList(growable: false);

Set<String> _trigramsFor(Iterable<String> tokens) => {
  for (final token in tokens)
    if (token.length >= 3)
      for (var offset = 0; offset <= token.length - 3; offset++)
        token.substring(offset, offset + 3),
};

class _SearchTerm {
  _SearchTerm(this.text) : letters = _letterMask(text);

  final String text;
  final int letters;
  late final Set<String> grams = _trigramsFor([text]);
}

int _letterMask(String value) {
  var bits = 0;
  for (var index = 0; index < value.length; index++) {
    bits |= 1 << (value.codeUnitAt(index) & 31);
  }
  return bits;
}

bool _withinEdits(int missing, int limit) {
  for (var index = 0; missing != 0 && index < limit; index++) {
    missing &= missing - 1;
  }
  return missing == 0;
}

double _bestToken(
  String token,
  List<_SearchTerm> variants,
  List<String> candidates,
  Map<String, double> fuzzy,
) {
  if (candidates.contains(token)) return 1;
  var best = 0.0;
  for (final variant in variants) {
    if (candidates.contains(variant.text)) return .92;
    if (variant.text.length >= 2 &&
        candidates.any((candidate) => candidate.startsWith(variant.text))) {
      best = math.max(best, variant.text == token ? .88 : .79);
    }
  }
  if (best > 0 || token.length < 3) return best;
  for (final candidate in candidates) {
    if (candidate.length < 3) continue;
    final score = fuzzy.length < 4096
        ? fuzzy.putIfAbsent(candidate, () => _fuzzyScore(candidate, variants))
        : fuzzy[candidate] ?? _fuzzyScore(candidate, variants);
    best = math.max(best, score);
  }
  return best;
}

double _fuzzyScore(String candidate, List<_SearchTerm> variants) {
  var best = 0.0;
  final candidateLetters = _letterMask(candidate);
  for (final variant in variants) {
    final text = variant.text;
    if (text.length < 3) continue;
    final maxLength = math.max(text.length, candidate.length);
    final allowed = maxLength >= 7 ? 2 : 1;
    if ((text.length - candidate.length).abs() > allowed) continue;
    if (_withinEdits(variant.letters & ~candidateLetters, allowed) &&
        _withinEdits(candidateLetters & ~variant.letters, allowed)) {
      final distance = _editDistance(text, candidate, allowed);
      if (distance <= allowed) {
        best = math.max(best, .78 - distance / maxLength * .25);
        continue;
      }
    }
    if (best < .6 && text.length >= 5 && candidate.length >= 5) {
      final shared = variant.grams.where(candidate.contains).length;
      final similarity =
          2 * shared / (variant.grams.length + candidate.length - 2);
      if (similarity >= .55) best = math.max(best, .4 + .2 * similarity);
    }
  }
  return best;
}

// Optimal string alignment, the bounded adjacent-transposition form of
// Damerau–Levenshtein. Only ranked index candidates reach this function.
int _editDistance(String a, String b, int limit) {
  final width = b.length + 1;
  final outOfBand = limit + 1;
  var previousPrevious = List<int>.filled(width, outOfBand);
  var previous = List<int>.generate(
    width,
    (index) => math.min(index, outOfBand),
  );
  var current = List<int>.filled(width, outOfBand);
  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    var rowMinimum = i;
    final lower = math.max(1, i - limit);
    final upper = math.min(b.length, i + limit);
    if (lower > 1) current[lower - 1] = outOfBand;
    if (upper < b.length) current[upper + 1] = outOfBand;
    for (var j = lower; j <= upper; j++) {
      final substitution = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var value = math.min(
        current[j - 1] + 1,
        math.min(previous[j] + 1, previous[j - 1] + substitution),
      );
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        value = math.min(value, previousPrevious[j - 2] + 1);
      }
      current[j] = value;
      rowMinimum = math.min(rowMinimum, value);
    }
    if (rowMinimum > limit) return limit + 1;
    final reused = previousPrevious;
    previousPrevious = previous;
    previous = current;
    current = reused;
  }
  return previous.last;
}
