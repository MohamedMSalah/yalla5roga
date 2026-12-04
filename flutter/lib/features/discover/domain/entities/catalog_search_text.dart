/// Bounded, language-normalized text used for catalog indexes and facet lists.
String normalizeCatalogText(String input) {
  final lower = input.toLowerCase();
  final decomposedArabic = lower
      .replaceAll(
        RegExp(r'[\u0610-\u061a\u0640\u064b-\u065f\u0670\u06d6-\u06ed]'),
        '',
      )
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll(RegExp('[ىئ]'), 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ة', 'ه')
      .replaceAll('ء', '');
  final buffer = StringBuffer();
  for (final code in decomposedArabic.runes) {
    if (code >= 0x660 && code <= 0x669) {
      buffer.write(code - 0x660);
    } else if (code >= 0x6f0 && code <= 0x6f9) {
      buffer.write(code - 0x6f0);
    } else {
      final char = String.fromCharCode(code);
      buffer.write(_accents[char] ?? char);
    }
  }
  return buffer.toString().replaceAll(RegExp('[^a-z0-9ا-ي]+'), ' ').trim();
}

const _accents = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ß': 'ss',
};

final _arabic = RegExp('[ا-ي]');
final _latin = RegExp('[a-z]');
final _digits = RegExp('[0-9]');

const _egyptianSpellings = [
  'maadi|maady|ma3adi|el maadi|المعادي|معادي',
  'mohandessin|mohandseen|mohandeseen|mohandisin|el mohandessin|المهندسين|مهندسين',
  'dokki|doki|el dokki|الدقي|دقي',
  'alexandria|eskendereya|iskandariya|iskandaria|es kendreya|الاسكندريه|اسكندريه',
  'cairo|kahera|qahera|القاهره|قاهره',
  'giza|gizah|geza|الجيزه|جيزه',
  'new cairo|tagamoa|التجمع|القاهره الجديده',
  'zamalek|zamalik|الزمالك|زمالك',
  'heliopolis|masr el gedida|مصر الجديده|هليوبوليس',
  'nasr city|madinet nasr|مدينه نصر',
  'egypt|masr|مصر',
  'mall|مول',
  'pyramids|piramids|بيراميدز|بيراميدس',
  'garden|hadika|7adi2a|حديقه',
  'park|بارك',
];

final _spellings = {
  for (final line in _egyptianSpellings)
    for (final name in line.split('|')) name: line.split('|'),
};

/// Alternative spellings and consonant keys never change display text.
Set<String> catalogTermVariants(String token) {
  if (token.isEmpty) return const {};
  final terms = {token, ...?_spellings[token]};
  for (final term in terms.toList(growable: false)) {
    if (term.contains(' ')) continue;
    final arabic = _arabic.hasMatch(term);
    final latin = _latin.hasMatch(term);
    if (arabic) {
      for (final spelling in [
        _romanize(term),
        _romanize(term, egyptian: true),
      ]) {
        if (spelling.isEmpty) continue;
        terms.add(spelling);
        if (spelling.length >= 4 &&
            (spelling.startsWith('al') || spelling.startsWith('el'))) {
          terms.add(spelling.substring(2));
        }
        final key = _consonants(spelling);
        if (key.length >= 3) terms.add(key);
      }
    } else if (latin && term.length >= 3) {
      final cleaned = _digits.hasMatch(term)
          ? term.replaceAllMapped(RegExp("[2356789]'?"), (match) {
              return _franco[match[0]] ?? match[0]!;
            })
          : term;
      terms.add(cleaned);
      final key = _consonants(cleaned);
      if (key.length >= 3) terms.add(key);
    }
  }
  return terms.where((term) => !term.contains(' ')).toSet();
}

const _arabicLetters = {
  'ا': 'a',
  'ب': 'b',
  'ت': 't',
  'ث': 'th',
  'ج': 'j',
  'ح': 'h',
  'خ': 'kh',
  'د': 'd',
  'ذ': 'dh',
  'ر': 'r',
  'ز': 'z',
  'س': 's',
  'ش': 'sh',
  'ص': 's',
  'ض': 'd',
  'ط': 't',
  'ظ': 'z',
  'ع': 'a',
  'غ': 'gh',
  'ف': 'f',
  'ق': 'q',
  'ك': 'k',
  'ل': 'l',
  'م': 'm',
  'ن': 'n',
  'ه': 'h',
  'و': 'w',
  'ي': 'y',
};

const _egyptianLetters = {'ا': 'e', 'ج': 'g', 'ق': 'k', 'ث': 's', 'ذ': 'z'};
const _franco = {
  '2': 'q',
  '3': 'a',
  "3'": 'gh',
  '5': 'kh',
  '6': 't',
  "6'": 'z',
  '7': 'h',
  '8': 'gh',
  '9': 's',
  "9'": 'd',
};

String _romanize(String input, {bool egyptian = false}) => input
    .split('')
    .map(
      (c) => (egyptian ? _egyptianLetters[c] : null) ?? _arabicLetters[c] ?? c,
    )
    .join();

String _consonants(String latin) => latin
    .replaceAll('gh', 'g')
    .replaceAll('kh', 'k')
    .replaceAll('ph', 'f')
    .replaceAll('ch', 'sh')
    .replaceAll('q', 'k')
    .replaceAll('p', 'b')
    .replaceAll('v', 'f')
    .replaceAll(RegExp('[aeiouyw]'), '')
    .replaceAllMapped(RegExp(r'(.)\1+'), (match) => match[1]!);

Set<String> catalogPhraseVariants(String text) {
  final normalized = normalizeCatalogText(text);
  return {if (normalized.isNotEmpty) normalized, ...?_spellings[normalized]};
}

bool catalogTextMatches(String query, Iterable<String> labels) {
  final normalized = normalizeCatalogText(query);
  if (normalized.isEmpty) return true;
  final terms = normalized.split(' ').map(catalogTermVariants).toList();
  for (final label in labels) {
    for (final phrase in catalogPhraseVariants(label)) {
      if (phrase.contains(normalized)) return true;
      final candidates = phrase.split(' ').expand(catalogTermVariants).toSet();
      if (terms.every(
        (variants) => variants.any(
          (term) => candidates.any(
            (candidate) =>
                candidate == term ||
                term.length >= 3 && candidate.startsWith(term),
          ),
        ),
      )) {
        return true;
      }
    }
  }
  return false;
}
